import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class FaceVerificationScreen extends StatefulWidget {
  final String firstName;
  final String lastName;
  final String dob;
  final String idType;
  final String idImageBase64;

  const FaceVerificationScreen({
    super.key,
    required this.firstName,
    required this.lastName,
    required this.dob,
    required this.idType,
    required this.idImageBase64,
  });

  @override
  State<FaceVerificationScreen> createState() => _FaceVerificationScreenState();
}

class _FaceVerificationScreenState extends State<FaceVerificationScreen> {
  CameraController? _controller;
  Future<void>? _initializeControllerFuture;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    final frontCamera = cameras.firstWhere(
      (camera) => camera.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _controller = CameraController(
      frontCamera,
      ResolutionPreset.high,
      enableAudio: false,
    );

    _initializeControllerFuture = _controller!.initialize();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _verifyIdentity() async {
    if (_controller == null || !_controller!.value.isInitialized) return;

    setState(() => _isProcessing = true);
    try {
      // 1. Capture Face
      final image = await _controller!.takePicture();
      final bytes = await image.readAsBytes();
      final faceImageBase64 = base64Encode(bytes);

      // 2. Step 1: Register and Verify (Existing flow)
      // This creates the verification record and gets the ID
      final response = await http.post(
        Uri.parse('http://10.0.2.2:5000/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'user_data': {
            'Given Name': widget.firstName,
            'Last Name': widget.lastName,
            'Date of Birth': widget.dob,
            'id_type': widget.idType,
          },
          'id_image': widget.idImageBase64,
          'face_image': faceImageBase64,
        }),
      );

      final result = jsonDecode(response.body);
      
      if ((response.statusCode == 201 || response.statusCode == 200) && result['success']) {
        final int verificationId = result['verification_id'];
        
        // 3. Step 2: Save the face image to user_faces table (New requirement)
        // We use multipart/form-data for the binary image storage
        final bool storageSuccess = await _saveFaceToStorage(verificationId, image);
        
        if (storageSuccess) {
          _showSuccessDialog(result['similarity'] ?? 0);
        } else {
          // Handled within _saveFaceToStorage or here if you want a specific message
          _showError('Identity verified, but face image storage failed.');
        }
      } else {
        _showError(result['message'] ?? 'Verification failed');
      }
    } catch (e) {
      _showError('Connection error: $e');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<bool> _saveFaceToStorage(int verificationId, XFile imageFile) async {
    try {
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('http://10.0.2.2:5000/save-face/$verificationId'),
      );
      
      // Use 'face' as the field name as expected by the backend Multer config
      request.files.add(
        await http.MultipartFile.fromPath(
          'face',
          imageFile.path,
          contentType: MediaType('image', 'jpeg'),
        ),
      );

      var streamedResponse = await request.send();
      var response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200) {
        debugPrint('DATABASE: Face image saved for ID: $verificationId');
        return true;
      } else {
        final errorResult = jsonDecode(response.body);
        _showError('Storage Error: ${errorResult['message']}');
        return false;
      }
    } catch (e) {
      debugPrint('UPLOAD ERROR: $e');
      return false;
    }
  }

  void _showSuccessDialog(num similarity) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Icon(Icons.check_circle, color: Colors.green, size: 60),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Verification Successful!', 
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 8),
            Text('Face similarity: ${similarity.toStringAsFixed(1)}%'),
            const SizedBox(height: 16),
            const Text('Your identity has been verified and saved.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
            child: const Text('Finish', style: TextStyle(color: Color(0xFF1B4332))),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message), 
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full Screen Camera Preview
          if (_initializeControllerFuture != null)
            FutureBuilder<void>(
              future: _initializeControllerFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.done) {
                  return FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: _controller!.value.previewSize!.height,
                      height: _controller!.value.previewSize!.width,
                      child: CameraPreview(_controller!),
                    ),
                  );
                } else {
                  return const Center(child: CircularProgressIndicator(color: Colors.white));
                }
              },
            ),
          
          // 2. Darkened Overlay with Cutout
          ColorFiltered(
            colorFilter: ColorFilter.mode(
              Colors.black.withOpacity(0.5),
              BlendMode.srcOut,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  decoration: const BoxDecoration(
                    color: Colors.black,
                    backgroundBlendMode: BlendMode.dstOut,
                  ),
                ),
                Center(
                  child: Container(
                    width: 280,
                    height: 380,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.all(Radius.elliptical(140, 190)),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 3. Oval Border
          Center(
            child: Container(
              width: 280,
              height: 380,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.all(Radius.elliptical(140, 190)),
              ),
            ),
          ),

          // Top Info and Back Button
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white, size: 28),
                          onPressed: () => Navigator.pop(context),
                        ),
                        const Expanded(
                          child: Text(
                            'Face Verification',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white, 
                              fontSize: 18, 
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Position your face within the oval',
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom Action Button
          Positioned(
            bottom: 40,
            left: 24,
            right: 24,
            child: _isProcessing
                ? const Center(child: CircularProgressIndicator(color: Colors.white))
                : ElevatedButton(
                    onPressed: _verifyIdentity,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF1B4332),
                      minimumSize: const Size(double.infinity, 60),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      elevation: 8,
                    ),
                    child: const Text(
                      'Verify Identity', 
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
