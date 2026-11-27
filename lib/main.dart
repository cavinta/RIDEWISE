import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:convert';
import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'screens/review_info_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final cameras = await availableCameras();
  runApp(RideeApp(cameras: cameras));
}

class RideeApp extends StatelessWidget {
  final List<CameraDescription> cameras;
  const RideeApp({super.key, required this.cameras});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ridee ID Autofill',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B4332),
          primary: const Color(0xFF1B4332),
          surface: const Color(0xFFF7FBF7),
        ),
        useMaterial3: true,
        fontFamily: 'Inter',
      ),
      home: ScanIDScreen(cameras: cameras),
    );
  }
}

class ScanIDScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const ScanIDScreen({super.key, required this.cameras});

  @override
  State<ScanIDScreen> createState() => _ScanIDScreenState();
}

class _ScanIDScreenState extends State<ScanIDScreen> {
  late CameraController _controller;
  late Future<void> _initializeControllerFuture;
  bool _isProcessing = false;
  String _selectedIdType = 'National identity card';

  @override
  void initState() {
    super.initState();
    _controller = CameraController(
      widget.cameras.first,
      ResolutionPreset.high,
      enableAudio: false,
    );
    _initializeControllerFuture = _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _processImage(XFile imageFile) async {
    debugPrint('DEBUG: Starting local OCR. Path: ${imageFile.path}');
    setState(() => _isProcessing = true);

    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final inputImage = InputImage.fromFilePath(imageFile.path);
      final RecognizedText recognizedText = await textRecognizer.processImage(inputImage);

      debugPrint('DEBUG: OCR complete. Recognized text: ${recognizedText.text}');

      Map<String, dynamic> extractedData = {};
      final lines = recognizedText.text.split('\n');

      for (int i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        final lowerLine = line.toLowerCase();

        // 1. DATE OF BIRTH
        if (!extractedData.containsKey('Date of Birth')) {
          if (lowerLine.contains('birth') || lowerLine.contains('dob') || 
              lowerLine.contains('kapanganakan') || lowerLine.contains('petsa')) {
            final dateRegex = RegExp(
              r'(\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{4}|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{1,2},?\s+\d{4})', 
              caseSensitive: false
            );
            for (int j = 0; j <= 2 && (i + j) < lines.length; j++) {
              final match = dateRegex.firstMatch(lines[i + j]);
              if (match != null) {
                extractedData['Date of Birth'] = match.group(0);
                break;
              }
            }
          }
        }

        // 2. PH DRIVER LICENSE SPECIAL CASE
        if (_selectedIdType == 'Driver License') {
          // Look for comma-separated line (Surname, First Middle)
          if (line.contains(',') && !line.contains(':') && !line.contains('/') && !lowerLine.contains('st.')) {
            final parts = line.split(',');
            if (parts.length >= 2) {
              String ln = parts[0].trim().replaceAll(RegExp(r'[^a-zA-Z\s]'), '');
              // User requested: ONLY the first name for Driver License
              String fn = parts[1].trim().split(' ')[0].replaceAll(RegExp(r'[^a-zA-Z\s]'), '');
              if (ln.length >= 2 && fn.length >= 2) {
                extractedData['Last Name'] = ln;
                extractedData['Given Name'] = fn;
                continue;
              }
            }
          }
          // Alternative: Label on one line, names on next
          if (lowerLine.contains('last name') && lowerLine.contains('first name') && i + 1 < lines.length) {
            String nextLine = lines[i + 1].trim();
            if (nextLine.contains(',')) {
              final parts = nextLine.split(',');
              extractedData['Last Name'] = parts[0].trim().replaceAll(RegExp(r'[^a-zA-Z\s]'), '');
              if (parts.length > 1) {
                extractedData['Given Name'] = parts[1].trim().split(' ')[0].replaceAll(RegExp(r'[^a-zA-Z\s]'), '');
              }
              i++;
              continue;
            }
          }
        }

        // 3. NATIONAL ID SPECIAL CASE (PhilID)
        if (_selectedIdType == 'National identity card') {
          // Last Name / Apelyido
          if (!extractedData.containsKey('Last Name') && (lowerLine.contains('surname') || lowerLine.contains('apelyido'))) {
            for (int j = 0; j <= 2 && (i + j) < lines.length; j++) {
              String potential = lines[i + j].replaceAll(RegExp(r'surname|apelyido|last|name|/|[:]', caseSensitive: false), '').trim();
              if (potential.length >= 2 && !RegExp(r'birth|sex|date|id|given|pangalan|republic|philippines|identity', caseSensitive: false).hasMatch(potential)) {
                extractedData['Last Name'] = potential;
                break;
              }
            }
          }
          // Given Name / Pangalan
          if (!extractedData.containsKey('Given Name') && (lowerLine.contains('given') || lowerLine.contains('pangalan'))) {
            for (int j = 0; j <= 2 && (i + j) < lines.length; j++) {
              String potential = lines[i + j].replaceAll(RegExp(r'given|pangalan|mga|name|names?|\(s\)|/|[:]', caseSensitive: false), '').trim();
              if (potential.length >= 2 && !RegExp(r'birth|sex|date|id|surname|apelyido|republic|philippines|identity|middle', caseSensitive: false).hasMatch(potential)) {
                extractedData['Given Name'] = potential;
                break;
              }
            }
          }
        }

        // 4. GENERIC FALLBACKS
        if (!extractedData.containsKey('Last Name')) {
          if (lowerLine.contains('last name') || lowerLine.contains('surname')) {
            String val = line.split(RegExp(r'last name|surname|:', caseSensitive: false)).last.trim();
            if (val.length >= 2 && !val.toLowerCase().contains('name') && !val.toLowerCase().contains('republic')) {
              extractedData['Last Name'] = val;
            }
          }
        }
        if (!extractedData.containsKey('Given Name')) {
          if (lowerLine.contains('first name') || lowerLine.contains('given name')) {
            String val = line.split(RegExp(r'first name|given name|:', caseSensitive: false)).last.trim();
            if (val.length >= 2 && !val.toLowerCase().contains('name') && !val.toLowerCase().contains('republic')) {
              extractedData['Given Name'] = val;
            }
          }
        }
      }

      // 5. FINAL FALLBACK: If we found one block that looks like a name but couldn't categorize it
      if (!extractedData.containsKey('Given Name') && !extractedData.containsKey('Last Name')) {
        for (var line in lines) {
          if (line.length > 8 && line.contains(' ') && !line.contains(':') && !line.contains('/')) {
            if (!RegExp(r'\d').hasMatch(line)) { // No numbers
              extractedData['Full Name'] = line.trim();
              break;
            }
          }
        }
      }

      extractedData['id_type'] = _selectedIdType;
      final bytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(bytes);

      if (!mounted) return;

      debugPrint('DEBUG: Navigating with data: $extractedData');
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ReviewInfoScreen(
            data: extractedData,
            idImageBase64: base64Image,
          ),
        ),
      );
    } catch (e) {
      debugPrint('DEBUG: OCR Error: $e');
      _showError('OCR Error: $e');
    } finally {
      textRecognizer.close();
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Future<void> _captureAndAnalyze() async {
    try {
      await _initializeControllerFuture;
      final image = await _controller.takePicture();
      await _processImage(image);
    } catch (e) {
      _showError('Camera error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FBF7),
      body: SafeArea(
        child: _isProcessing
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: Color(0xFF1B4332)),
                    SizedBox(height: 16),
                    Text('Extracting ID details...', 
                        style: TextStyle(color: Color(0xFF1B4332), fontWeight: FontWeight.w600)),
                  ],
                ),
              )
            : SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: Colors.black),
                              onPressed: () {},
                            ),
                          ),
                          const Expanded(
                            child: Center(
                              child: Text(
                                'ID autofill',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1B4332),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 48),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: List.generate(5, (index) {
                          return Expanded(
                            child: Container(
                              height: 4,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: index < 2 ? const Color(0xFF1B4332) : Colors.grey.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'ID AUTOFILL',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Scan your ID',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF1B4332)),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Scan your valid ID to automatically fill in your personal information.',
                        style: TextStyle(fontSize: 15, color: Colors.grey, height: 1.4),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: _selectedIdType,
                            icon: const Icon(Icons.keyboard_arrow_down),
                            items: ['National identity card', 'Passport', 'Driver License']
                                .map((String value) => DropdownMenuItem<String>(value: value, child: Text(value)))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedIdType = val);
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Container(
                          height: 260,
                          width: double.infinity,
                          color: Colors.black,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              FutureBuilder<void>(
                                future: _initializeControllerFuture,
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState == ConnectionState.done) {
                                    return CameraPreview(_controller);
                                  } else {
                                    return const Center(child: CircularProgressIndicator());
                                  }
                                },
                              ),
                              Positioned.fill(child: CustomPaint(painter: CornerPainter())),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      OutlinedButton(
                        onPressed: () async {
                          final picker = ImagePicker();
                          final image = await picker.pickImage(source: ImageSource.gallery);
                          if (image != null) await _processImage(image);
                        },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 56),
                          side: BorderSide(color: Colors.grey.shade300),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          backgroundColor: Colors.white,
                        ),
                        child: const Text('Upload from Gallery', style: TextStyle(color: Color(0xFF1B4332), fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _captureAndAnalyze,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1B4332),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 56),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: const Text('Capture Document', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class CornerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFB7D332)..strokeWidth = 3..style = PaintingStyle.stroke;
    const cornerLength = 20.0;
    const padding = 40.0;
    canvas.drawPath(Path()..moveTo(padding, padding + cornerLength)..lineTo(padding, padding)..lineTo(padding + cornerLength, padding), paint);
    canvas.drawPath(Path()..moveTo(size.width - padding - cornerLength, padding)..lineTo(size.width - padding, padding)..lineTo(size.width - padding, padding + cornerLength), paint);
    canvas.drawPath(Path()..moveTo(padding, size.height - padding - cornerLength)..lineTo(padding, size.height - padding)..lineTo(padding + cornerLength, size.height - padding), paint);
    canvas.drawPath(Path()..moveTo(size.width - padding - cornerLength, size.height - padding)..lineTo(size.width - padding, size.height - padding)..lineTo(size.width - padding, size.height - padding - cornerLength), paint);
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
