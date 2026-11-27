import 'package:flutter/material.dart';
import 'face_verification_screen.dart';

class ReviewInfoScreen extends StatefulWidget {
  final Map<String, dynamic> data;
  final String idImageBase64;

  const ReviewInfoScreen({
    super.key,
    required this.data,
    required this.idImageBase64,
  });

  @override
  State<ReviewInfoScreen> createState() => _ReviewInfoScreenState();
}

class _ReviewInfoScreenState extends State<ReviewInfoScreen> {
  late TextEditingController _firstNameController;
  late TextEditingController _lastNameController;
  late TextEditingController _dobController;
  late TextEditingController _idTypeController;

  @override
  void initState() {
    super.initState();
    
    _firstNameController = TextEditingController(
      text: _findValue(['Given Name', 'Given Names', 'First Name', 'Name', 'Full Name', 'name'])
    );
    _lastNameController = TextEditingController(
      text: _findValue(['Surname', 'Last Name', 'Family Name', 'surname'])
    );
    _dobController = TextEditingController(
      text: _findValue(['Date of Birth', 'Birth Date', 'DOB', 'Birth', 'Birthday', 'date_of_birth'])
    );
    _idTypeController = TextEditingController(
      text: widget.data['id_type'] ?? 'National identity card'
    );

    // Smart split logic: If "Name" contains a space and "Last Name" is empty
    if (_firstNameController.text.isNotEmpty && _lastNameController.text.isEmpty) {
      final trimmedName = _firstNameController.text.trim();
      final nameParts = trimmedName.split(' ');
      if (nameParts.length > 1) {
        _lastNameController.text = nameParts.last;
        _firstNameController.text = nameParts.sublist(0, nameParts.length - 1).join(' ');
      }
    }
  }

  String _findValue(List<String> keys) {
    for (var key in keys) {
      if (widget.data.containsKey(key) && widget.data[key] != null) {
        String val = widget.data[key].toString().trim();
        if (val.isNotEmpty) return val;
      }
      final match = widget.data.entries.firstWhere(
        (e) => e.key.toLowerCase() == key.toLowerCase(),
        orElse: () => const MapEntry('', null),
      );
      if (match.value != null) {
        String val = match.value.toString().trim();
        if (val.isNotEmpty) return val;
      }
    }
    return '';
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _dobController.dispose();
    _idTypeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16.0),
          child: Center(
            child: Container(
              height: 40,
              width: 40,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.arrow_back_ios_new, size: 16, color: Colors.black),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
        ),
        title: const Text(
          'ID autofill',
          style: TextStyle(color: Color(0xFF1B4332), fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),
                    // Progress Bar
                    Row(
                      children: List.generate(5, (index) {
                        return Expanded(
                          child: Container(
                            height: 4,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: index < 2 ? const Color(0xFF1B4332) : Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'OPTIONAL / REGISTRATION ASSISTANCE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1B4332),
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Review your information',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1B4332),
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Your surname may be misread. Review the sample correction before autofill.',
                      style: TextStyle(fontSize: 15, color: Colors.grey, height: 1.4),
                    ),
                    const SizedBox(height: 32),
                    
                    // Row for First and Last Name
                    Row(
                      children: [
                        Expanded(child: _buildField('First name', _firstNameController)),
                        const SizedBox(width: 16),
                        Expanded(child: _buildField('Last name', _lastNameController)),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildField('Date of birth', _dobController, hint: 'June 15, 1997'),
                    const SizedBox(height: 24),
                    
                    const Text(
                      "Gender isn't shown on this sample ID. You can enter it manually in your form.",
                      style: TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                    const SizedBox(height: 24),
                    
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () {},
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: Colors.grey.shade300),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text(
                          'Edit extracted information',
                          style: TextStyle(color: Color(0xFF1B4332), fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'ID scanning only autofills information. It does not verify your identity.',
                      style: TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
            
            // Bottom Action Area
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                children: [
                  ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => FaceVerificationScreen(
                            firstName: _firstNameController.text,
                            lastName: _lastNameController.text,
                            dob: _dobController.text,
                            idType: _idTypeController.text,
                            idImageBase64: widget.idImageBase64,
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1B4332),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 58),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 0,
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Review Correction', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward, size: 20),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Review before replacing any existing information.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildField(String label, TextEditingController controller, {String? hint}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1B4332)),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey.shade400),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade200),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF1B4332), width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
