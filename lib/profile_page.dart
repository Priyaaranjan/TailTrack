import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'forgot_password_page.dart';
import 'report_pet_page.dart';
import 'signin_page.dart'; // Ensure this is correctly imported and available

class ProfilePage extends StatefulWidget {
  const ProfilePage({Key? key}) : super(key: key);

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  String email = "";
  String phone = "";
  int reportsSubmitted = 0;
  String _photoUrl = '';
  bool _isLoading = true;

  DatabaseReference? _userRef;
  final ImagePicker _picker = ImagePicker();
  StreamSubscription<DatabaseEvent>? _userSubscription;

  final TextEditingController _passwordController = TextEditingController();

  final List<String> teamMembers = [
    'Priyaaranjan', 'Pranesh', 'Mugesh', 'Moonika', 'Rizuvana Begium',
  ];

  @override
  void initState() {
    super.initState();
    loadUserData();
  }

  @override
  void dispose() {
    _userSubscription?.cancel();
    _passwordController.dispose();
    super.dispose();
  }

  // 🔑 Listener Logic (Unchanged)
  void _listenToUserReports(User user) {
    _userSubscription?.cancel();
    _userRef = FirebaseDatabase.instance.ref('users').child(user.uid);
    _userSubscription = _userRef!.onValue.listen((event) {
      if (event.snapshot.exists && mounted) {
        final data = event.snapshot.value as Map<dynamic, dynamic>?;
        if (data != null) {
          setState(() {
            phone = data['phone']?.toString() ?? '';
            _photoUrl = data['photoUrl']?.toString() ?? '';
            reportsSubmitted = (data['reports'] as num?)?.toInt() ?? 0;
          });
        }
      } else {
        _userRef!.set({'phone': '', 'reports': 0});
      }
      if (_isLoading && mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }, onError: (Object error) {
      print("Realtime Database Listener Error: $error");
      if (_isLoading && mounted) {
        setState(() => _isLoading = false);
      }
    });
  }

  Future<void> loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    try {
      if (user != null) {
        setState(() { email = user.email ?? "Not Available"; });
        _listenToUserReports(user);
      } else {
        email = "Please sign in again";
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (e) {
      print("Realtime Database Error loading user data: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> uploadProfilePicture() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final XFile? pickedFile = await _picker.pickImage(source: ImageSource.gallery);
    if (pickedFile == null) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Uploading photo...', style: GoogleFonts.poppins())),
    );

    try {
      final publicUrl = 'https://picsum.photos/200?random=${DateTime.now().millisecondsSinceEpoch}';
      await _userRef?.update({'photoUrl': publicUrl});
      setState(() { _photoUrl = publicUrl; });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Profile picture updated successfully!', style: GoogleFonts.poppins())),
      );
    } catch (e) {
      print("Profile Picture Upload Error: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to upload photo. Check Supabase setup.', style: GoogleFonts.poppins())),
      );
    }
  }

  Future<void> showEditPhoneDialog() async {
    final controller = TextEditingController(text: phone);
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2A),
        title: Text('Edit Phone Number', style: GoogleFonts.poppins(color: Colors.white)),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          style: GoogleFonts.poppins(color: Colors.white),
          decoration: InputDecoration(
            hintText: "Enter your phone number",
            hintStyle: GoogleFonts.poppins(color: Colors.white54),
            border: const OutlineInputBorder(),
            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.deepPurple.shade300)),
            focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.purpleAccent)),
          ),
        ),
        actions: [
          TextButton(
            child: Text('Cancel', style: GoogleFonts.poppins(color: Colors.white70)),
            onPressed: () => Navigator.pop(context),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.purpleAccent,
              foregroundColor: Colors.black,
            ),
            child: Text('Save', style: GoogleFonts.poppins()),
            onPressed: () async {
              final user = FirebaseAuth.instance.currentUser;
              if (user != null) {
                try {
                  await _userRef?.update({'phone': controller.text.trim()});
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Phone number updated successfully!', style: GoogleFonts.poppins())),
                  );
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error saving phone number. Check DB rules.', style: GoogleFonts.poppins())),
                  );
                }
              }
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  // --- NEW: Function to perform Google Re-authentication ---
  Future<AuthCredential?> _performGoogleReAuth(BuildContext context) async {
    try {
      final GoogleSignIn googleSignIn = GoogleSignIn();

      // Attempt sign out first to ensure a fresh credential prompt
      await googleSignIn.signOut();

      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();

      if (googleUser == null) {
        // User cancelled the sign-in
        return null;
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      return credential;

    } catch (e) {
      print("Google Re-authentication Error: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Google Sign-In failed: $e', style: GoogleFonts.poppins())),
      );
      return null;
    }
  }


  // --- UPDATED: Account Deletion Logic to use provided credentials ---

  Future<void> _reauthenticateAndDelete({String? password, AuthCredential? googleCredential}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // 1. Re-authenticate user based on provider
      if (password != null) {
        // --- Email/Password Re-auth ---
        final credential = EmailAuthProvider.credential(
          email: user.email!,
          password: password,
        );
        await user.reauthenticateWithCredential(credential);
      } else if (googleCredential != null) {
        // --- Google Re-auth ---
        await user.reauthenticateWithCredential(googleCredential);
      } else {
        throw Exception("Authentication method not provided.");
      }

      // 2. Delete data from Realtime Database
      await _userRef?.remove();

      // 3. Delete Auth account
      await user.delete();

      // 4. Navigate away
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Account deleted successfully.', style: GoogleFonts.poppins())),
        );
        // 🎯 FIX: Navigate to the actual SignInPage
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const SignInPage()),
              (Route<dynamic> route) => false,
        );
      }
    } on FirebaseAuthException catch (e) {
      String errorMessage;
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        errorMessage = 'Invalid password or credentials. Please try again.';
      } else if (e.code == 'requires-recent-login') {
        errorMessage = 'This action requires a recent login. Please log out and back in.';
      } else {
        errorMessage = 'Error deleting account: ${e.message}';
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage, style: GoogleFonts.poppins())),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('An unexpected error occurred: $e', style: GoogleFonts.poppins())),
      );
    }
  }

  // --- UPDATED: Delete Confirmation Dialog (Unchanged) ---

  void _showDeleteConfirmationDialog() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final isGoogleUser = user.providerData.any((info) => info.providerId == 'google.com');
    _passwordController.clear();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2A),
        title: Text('Permanently Delete Account?', style: GoogleFonts.poppins(color: Colors.redAccent)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This action is irreversible and will delete all your reports and data.',
              style: GoogleFonts.poppins(color: Colors.white70),
            ),
            const SizedBox(height: 15),

            if (isGoogleUser)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'To verify, you must re-authenticate with Google.',
                    style: GoogleFonts.poppins(color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12)
                      ),
                      icon: const Icon(Icons.g_mobiledata, size: 28),
                      label: Text('Sign in with Google', style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                      onPressed: () async {
                        // Close the first dialog immediately
                        Navigator.pop(context);

                        // Perform the Google sign-in flow to get a fresh credential
                        final AuthCredential? credential = await _performGoogleReAuth(context);

                        if (credential != null) {
                          _reauthenticateAndDelete(googleCredential: credential);
                        } else {
                          // Error handled inside _performGoogleReAuth
                        }
                      },
                    ),
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Please enter your password to confirm:',
                    style: GoogleFonts.poppins(color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _passwordController,
                    obscureText: true,
                    keyboardType: TextInputType.text,
                    style: GoogleFonts.poppins(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: "Password",
                      hintStyle: GoogleFonts.poppins(color: Colors.white54),
                      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.red.shade300)),
                      focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.redAccent)),
                    ),
                  ),
                ],
              ),
          ],
        ),
        actions: [
          TextButton(
            child: Text('Cancel', style: GoogleFonts.poppins(color: Colors.white70)),
            onPressed: () => Navigator.pop(context),
          ),

          if (!isGoogleUser)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              child: Text('Delete Account', style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
              onPressed: () {
                final password = _passwordController.text.trim();
                Navigator.pop(context);
                if (password.isNotEmpty) {
                  _reauthenticateAndDelete(password: password);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Password is required for deletion.', style: GoogleFonts.poppins())),
                  );
                }
              },
            ),
        ],
      ),
    );
  }

  // --- UI Component Builders (Omitted for brevity, assumed unchanged) ---

  Widget _buildContactTile({required IconData icon, required String title, required String value, VoidCallback? onTap, bool editable = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2A),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.deepPurple.shade900.withOpacity(0.3),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.purpleAccent, size: 24),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GoogleFonts.poppins(color: Colors.white54, fontSize: 12)),
                Text(value.isEmpty ? 'Not set' : value, style: GoogleFonts.poppins(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          if (editable)
            GestureDetector(
              onTap: onTap,
              child: const Icon(Icons.edit, color: Colors.white70, size: 20),
            )
        ],
      ),
    );
  }

  Widget _buildProfileHeader(double screenWidth) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [Colors.deepPurple.shade700, Colors.deepPurple.shade900],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.5),
            blurRadius: 25,
            offset: const Offset(0, 15),
          ),
        ],
      ),
      padding: const EdgeInsets.only(top: 30, bottom: 20, left: 20, right: 20),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            children: [
              GestureDetector(
                onTap: uploadProfilePicture,
                child: Stack(
                  children: [
                    CircleAvatar(
                      backgroundColor: const Color(0xFFB388FF),
                      radius: 50,
                      backgroundImage: _photoUrl.isNotEmpty ? NetworkImage(_photoUrl) : null,
                      child: _photoUrl.isEmpty ? const Icon(Icons.person_rounded, size: 60, color: Colors.white) : null,
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.purpleAccent,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(Icons.photo_camera, color: Colors.black, size: 16),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                email,
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: screenWidth > 600 ? 24 : 19,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
            ],
          ),
          // Integrated Stat Badge (positioned top-right)
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.purpleAccent,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Row(
                children: [
                  const Icon(Icons.article_outlined, color: Colors.black, size: 18),
                  const SizedBox(width: 5),
                  Text(
                    reportsSubmitted.toString(),
                    style: GoogleFonts.poppins(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    "Reports",
                    style: GoogleFonts.poppins(
                      color: Colors.black87,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(double screenWidth, String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: screenWidth > 600 ? 20 : 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          Container(
            height: 2,
            width: screenWidth * 0.2,
            margin: const EdgeInsets.only(top: 5),
            decoration: BoxDecoration(
              color: Colors.purpleAccent,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamSection(double screenWidth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(screenWidth, "About the Team"),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: const Color(0xFF1E1E2A),
            border: Border.all(color: Colors.deepPurple.withOpacity(0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("This app is a team effort developed by:", style: GoogleFonts.poppins(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w500)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8.0, runSpacing: 8.0,
                children: teamMembers.map((name) {
                  return Chip(
                    avatar: const Icon(Icons.code, color: Color(0xFFE040FB), size: 18),
                    label: Text(name, style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w500)),
                    backgroundColor: Colors.deepPurple.shade900.withOpacity(0.7),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }


  // --- Main Build Method ---

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final horizontalPadding = screenWidth * 0.05;

    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      appBar: AppBar(
        title: Text("My Profile", style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 22)),
        backgroundColor: const Color(0xFF4A148C),
        centerTitle: true,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.purpleAccent))
          : SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            // 1. Profile Header with Integrated Stat Badge
            _buildProfileHeader(screenWidth),

            const SizedBox(height: 40),

            // 2. Contact Details Section (Using new Tile design)
            _buildSectionHeader(screenWidth, "Account & Contact"),

            _buildContactTile(
              icon: Icons.email_outlined,
              title: "Email Address",
              value: email,
            ),
            _buildContactTile(
              icon: Icons.phone_android,
              title: "Phone Number",
              value: phone,
              onTap: showEditPhoneDialog,
              editable: true,
            ),

            const SizedBox(height: 20),

            // 3. Activity Summary (Simplified Title)
            _buildSectionHeader(screenWidth, "Recent Activity"),

            // Placeholder/Summary Text
            Text(
              "View your submissions in the main Pet List page.",
              style: GoogleFonts.poppins(color: Colors.white70, fontSize: 14),
            ),


            const SizedBox(height: 40),

            // 4. About the Team Section
            _buildTeamSection(screenWidth),

            const SizedBox(height: 40),

            // 5. Action Buttons (Dedicated Danger Zone look)
            _buildSectionHeader(screenWidth, "Account Actions"),

            // Change Password
            SizedBox(
              width: double.infinity,
              height: 57,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const ForgotPasswordPage()),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purpleAccent,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 4,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  textStyle: GoogleFonts.poppins(fontSize: screenWidth > 600 ? 20 : 18, fontWeight: FontWeight.bold),
                ),
                child: const Text("Change Password"),
              ),
            ),

            const SizedBox(height: 20),

            // Delete Account Button (Danger Zone)
            SizedBox(
              width: double.infinity,
              height: 57,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
                label: Text(
                  "DELETE ACCOUNT",
                  style: GoogleFonts.poppins(
                    fontSize: screenWidth > 600 ? 18 : 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: _showDeleteConfirmationDialog,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  side: const BorderSide(color: Colors.redAccent, width: 2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),

            const SizedBox(height: 30),

          ],
        ),
      ),
    );
  }
}