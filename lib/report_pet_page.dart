import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'map_picker_page.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ReportPetPage extends StatefulWidget {
  const ReportPetPage({super.key});

  @override
  State<ReportPetPage> createState() => _ReportPetPageState();
}

class _ReportPetPageState extends State<ReportPetPage> {
  final _formKey = GlobalKey<FormState>();

  final _petNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _contactController = TextEditingController();
  final _locationController = TextEditingController();

  File? _imageFile;
  // Statuses: Lost, Found, Stray, Available for Adoption, Injured
  String _status = 'Lost';
  String _petType = 'Dog';

  double? _latitude;
  double? _longitude;

  // Use the prefixed reference
  final DatabaseReference dbRef = FirebaseDatabase.instance.ref().child('pets');
  final supabase = Supabase.instance.client;

  // Pick Image
  Future<void> _pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked != null) {
        setState(() => _imageFile = File(picked.path));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Image error: $e")));
    }
  }

  // Pick Location
  Future<void> _pickLocation() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const MapPickerPage()),
    );

    if (result != null && result is Map<String, dynamic>) {
      setState(() {
        _locationController.text = result['address']?.toString() ?? '';
        _latitude = result['lat'] as double?;
        _longitude = result['lng'] as double?;
      });
    }
  }

  // Upload Image
  Future<String?> _uploadImageToSupabase(File image) async {
    try {
      final fileName = "pet_${DateTime.now().millisecondsSinceEpoch}.jpg";
      final filePath = "uploads/$fileName";

      await supabase.storage.from('pet_images').upload(filePath, image);
      return supabase.storage.from('pet_images').getPublicUrl(filePath);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Upload error: $e")));
      return null;
    }
  }

  // Submit Report
  Future<void> _submitReport() async {
    if (!_formKey.currentState!.validate()) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Submitting...")),
    );

    try {
      String? imageUrl;

      if (_imageFile != null) {
        imageUrl = await _uploadImageToSupabase(_imageFile!);
      }

      // Get current user ID to link the report to the user
      final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? 'anonymous';

      await dbRef.push().set({
        "user_id": currentUserId, // Added user ID for tracking stats and ownership
        "pet_name": _petNameController.text.trim(),
        "description": _descriptionController.text.trim(),
        "status": _status,
        "pet_type": _petType,
        "location": _locationController.text.trim(),
        "latitude": _latitude,
        "longitude": _longitude,
        "contact": _contactController.text.trim(),
        "image_url": imageUrl ?? "",
        "createdAt": DateTime.now().toIso8601String(),
      });

      // *** Removed increment logic to resolve compilation errors ***

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Reported Successfully")),
      );

      // FULL RESET
      _formKey.currentState!.reset();
      setState(() {
        _imageFile = null;
        _latitude = null;
        _longitude = null;
        _status = "Lost"; // Reset status
        _petType = "Dog"; // Reset type
      });

      _petNameController.clear();
      _descriptionController.clear();
      _contactController.clear();
      _locationController.clear();

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      appBar: AppBar(
        backgroundColor: const Color(0xFF6A0DAD),
        title: const Text("Report Pet Incident",
            style: TextStyle(color: Colors.white)),
        centerTitle: true,
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 20),

            Form(
              key: _formKey,
              child: Column(
                children: [
                  // IMAGE PICKER (BIGGER)
                  GestureDetector(
                    onTap: _pickImage,
                    child: _imageFile == null
                        ? Container(
                      height: 260,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.deepPurple.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: Colors.deepPurpleAccent, width: 1.2),
                      ),
                      child: const Center(
                        child: Icon(Icons.camera_alt,
                            size: 70, color: Colors.deepPurpleAccent),
                      ),
                    )
                        : ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.file(
                        _imageFile!,
                        height: 260,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),

                  const SizedBox(height: 25),

                  // INPUT CONTAINER
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.deepPurpleAccent),
                    ),
                    child: Column(
                      children: [
                        _buildTextFormField(
                          controller: _petNameController,
                          label: "Pet Name",
                          icon: Icons.pets,
                          validatorMessage: "Enter Pet Name",
                        ),

                        const SizedBox(height: 15),

                        _buildDescriptionField(),

                        const SizedBox(height: 15),

                        _buildDropdownField(
                          label: "Pet Type",
                          icon: Icons.category,
                          value: _petType,
                          items: ["Dog", "Cat", "Bird", "Other"],
                          onChange: (v) => setState(() => _petType = v!),
                        ),

                        const SizedBox(height: 15),

                        // UPDATED STATUS DROPDOWN with new options
                        _buildDropdownField(
                          label: "Status",
                          icon: Icons.report,
                          value: _status,
                          items: ["Lost", "Found", "Stray", "Available for Adoption", "Injured or Met with Accident"],
                          onChange: (v) => setState(() => _status = v!),
                        ),

                        const SizedBox(height: 15),

                        _buildLocationField(),

                        const SizedBox(height: 15),

                        _buildTextFormField(
                          controller: _contactController,
                          label: "Contact Number",
                          icon: Icons.phone,
                          validatorMessage: "Enter Contact Number",
                          isNumber: true,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),

                  ElevatedButton(
                    onPressed: _submitReport,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurpleAccent,
                      padding: const EdgeInsets.symmetric(
                          vertical: 16, horizontal: 40),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30)),
                    ),
                    child: const Text("Submit Report",
                        style: TextStyle(color: Colors.white, fontSize: 17)),
                  ),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  // --- Refactored Input Builders ---

  Widget _buildTextFormField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool isNumber = false,
    required String validatorMessage,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: isNumber ? TextInputType.phone : TextInputType.text,
      style: const TextStyle(color: Colors.white),
      validator: (v) => v!.isEmpty ? validatorMessage : null,
      decoration: InputDecoration(
        prefixIcon: Icon(icon, color: Colors.deepPurpleAccent),
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        enabledBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Colors.deepPurpleAccent)),
      ),
    );
  }

  // DESCRIPTION FIELD (MULTILINE)
  Widget _buildDescriptionField() {
    return TextFormField(
      controller: _descriptionController,
      maxLines: 3,
      style: const TextStyle(color: Colors.white),
      decoration: const InputDecoration(
        labelText: "Description",
        labelStyle: TextStyle(color: Colors.white70),
        prefixIcon: Icon(Icons.description, color: Colors.deepPurpleAccent),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: Colors.deepPurpleAccent),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: Colors.deepPurple),
        ),
        contentPadding: EdgeInsets.symmetric(vertical: 10),
      ),
      validator: (v) => v!.isEmpty ? "Enter Description" : null,
    );
  }


  // DROPDOWN
  Widget _buildDropdownField({
    required String label,
    required IconData icon,
    required String value,
    required List<String> items,
    required Function(String?) onChange,
  }) {
    return DropdownButtonFormField<String>(
      value: value,
      dropdownColor: Colors.black87,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        prefixIcon: Icon(icon, color: Colors.deepPurpleAccent),
      ),
      items: items
          .map((item) => DropdownMenuItem(
        value: item,
        child: Text(item, style: const TextStyle(color: Colors.white)),
      ))
          .toList(),
      onChanged: onChange,
    );
  }

  // LOCATION FIELD
  Widget _buildLocationField() {
    return TextFormField(
      controller: _locationController,
      readOnly: true,
      style: const TextStyle(color: Colors.white),
      validator: (v) => v!.isEmpty ? "Select Location" : null,
      decoration: InputDecoration(
        prefixIcon:
        const Icon(Icons.location_on, color: Colors.deepPurpleAccent),
        suffixIcon: IconButton(
          icon: const Icon(Icons.map, color: Colors.deepPurpleAccent),
          onPressed: _pickLocation,
        ),
        labelText: "Location",
        labelStyle: const TextStyle(color: Colors.white70),
        enabledBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Colors.deepPurpleAccent)),
      ),
    );
  }
}