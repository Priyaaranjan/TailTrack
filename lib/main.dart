import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
// Corrected Firebase package imports
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_database/firebase_database.dart';
import 'dart:async'; // Added for StreamSubscription

// Corrected external package imports (using standard package: prefix)
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Placeholder imports for other pages
import 'report_pet_page.dart'; // Assuming this exists
import 'pet_list.dart'; // Assuming this exists
import 'signin_page.dart'; // Assuming this exists
import 'profile_page.dart'; // Assuming this exists

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();

  // Initialization for App Check
  await FirebaseAppCheck.instance.activate(
    androidProvider:
    kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
    appleProvider:
    kDebugMode ? AppleProvider.debug : AppleProvider.deviceCheck,
  );

  await Supabase.initialize(
    url: 'https://yactlpnmupdgowkvrysx.supabase.co',
    anonKey:
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InlhY3RscG5tdXBkZ293a3ZyeXN4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjE3NDk4NzQsImV4cCI6MjA3NzMyNTg3NH0.nHEscWcbaNGXNHp1etE2M9qWqUO22K7xHsUIZc2gMb4',
  );

  runApp(const RescueApp());
}

// ------------------------------------------------------------
// APP ROOT
// ------------------------------------------------------------

class RescueApp extends StatelessWidget {
  const RescueApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rescue, Reunite, Rehome',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF121212),
        colorScheme: const ColorScheme.dark(
          primary: Colors.deepPurple,
          secondary: Colors.purpleAccent,
        ),
        textTheme: GoogleFonts.poppinsTextTheme(
          ThemeData.dark().textTheme,
        ),
      ),
      home: const AuthGate(),
    );
  }
}

// ------------------------------------------------------------
// AUTH GATE
// ------------------------------------------------------------

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<fb_auth.User?>(
      stream: fb_auth.FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        } else if (snapshot.hasData) {
          return const HomePage();
        } else {
          return const SignInPage();
        }
      },
    );
  }
}

// ------------------------------------------------------------
// HOME PAGE
// ------------------------------------------------------------

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _notificationCount = 0;
  final List<Map<String, dynamic>> _notifications = [];
  // Define the maximum size for the notification queue
  static const int _maxNotificationSize = 5;

  late DatabaseReference petsRef;
  bool hasSeenFirstPopup = false;
  // Use a StreamSubscription to control the listener
  StreamSubscription? _petSubscription; // <<< Added StreamSubscription

  @override
  void initState() {
    super.initState();
    // 1. Initialize Realtime Database reference
    petsRef = FirebaseDatabase.instance.ref("pets");
    _loadPopupPref();
    // 2. Start the real-time listener safely
    _listenToPetReports();
  }

  @override
  void dispose() {
    // 3. IMPORTANT: Cancel the subscription when the widget is disposed
    _petSubscription?.cancel();
    super.dispose();
  }

  // ------------------------------------------------------------
  // LOAD STORED FLAG (HAS USER SEEN FIRST POPUP?)
  // ------------------------------------------------------------
  Future<void> _loadPopupPref() async {
    final prefs = await SharedPreferences.getInstance();
    hasSeenFirstPopup = prefs.getBool("seen_first_pet_popup") ?? false;
  }

  // ------------------------------------------------------------
  // LISTEN TO NEW PET REPORTS (THE REAL-TIME NOTIFICATION CORE)
  // ------------------------------------------------------------
  void _listenToPetReports() {
    // 🔑 FIX: Check for authenticated user before setting up the listener
    final user = fb_auth.FirebaseAuth.instance.currentUser;
    if (user == null) {
      // If no user is found, DO NOT attach the listener.
      return;
    }

    // Attach the listener and store the subscription
    _petSubscription = petsRef.onChildAdded.listen((event) async {
      if (!mounted) return;

      final data = event.snapshot.value as Map?;
      if (data == null) return;

      String name = data["pet_name"] ?? "A pet";
      String status = data["status"] ?? "Reported";
      String location = data["location"] ?? "";
      String message = location.isNotEmpty
          ? "New Report: $name has been reported $status in $location."
          : "New Report: $name has been reported $status.";

      // 1. Update UI state for Notification Badge and history list
      setState(() {
        _notificationCount++;

        // Add new notification to the front (index 0) - newest first
        _notifications.insert(0, {
          "title": "Pet Reported",
          "message": message,
          "time": DateTime.now().toString(),
        });

        // QUEUE LOGIC: If the list size exceeds the limit (5), remove the last item.
        if (_notifications.length > _maxNotificationSize) {
          _notifications.removeLast();
        }
      });

      // 2. Show POPUP ONLY THE FIRST TIME — EVER
      if (!hasSeenFirstPopup) {
        _showOneTimePopup(message);
      }

      // 3. Show a standard SnackBar for immediate, non-intrusive feedback
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.deepPurple,
          content: Text(message, style: const TextStyle(color: Colors.white)),
        ),
      );
    });
  }

  // ------------------------------------------------------------
  // ONE-TIME POPUP FUNCTION
  // ------------------------------------------------------------
  Future<void> _showOneTimePopup(String message) async {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: const Color(0xFF1E1E2A),
          title: const Text(
            "New Pet Report",
            style: TextStyle(color: Colors.white),
          ),
          content: Text(
            message,
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                prefs.setBool("seen_first_pet_popup", true);

                setState(() => hasSeenFirstPopup = true);

                Navigator.pop(context);
              },
              child: const Text("OK", style: TextStyle(color: Colors.purpleAccent)),
            ),
          ],
        ),
      );
    });
  }

  // ------------------------------------------------------------
  // OPEN NOTIFICATION LIST
  // ------------------------------------------------------------
  void _openNotificationPage() {
    // Only reset count if there are notifications to display
    if (_notificationCount > 0) {
      setState(() => _notificationCount = 0);
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E2A),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              "Recent Notifications (Max ${_maxNotificationSize})",
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _notifications.length,
              itemBuilder: (context, index) {
                final item = _notifications[index];
                return ListTile(
                  leading: const Icon(Icons.notifications, color: Colors.purpleAccent),
                  title: Text(item["title"], style: const TextStyle(color: Colors.white)),
                  subtitle:
                  Text(item["message"], style: const TextStyle(color: Colors.white70)),
                );
              },
            ),
          ),
          if (_notifications.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20.0),
                child: Text("No recent notifications.", style: TextStyle(color: Colors.grey)),
              ),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // BUILD UI
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      appBar: AppBar(
        title: Text("Rescue, Reunite, Rehome",
            style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          Stack(
            children: [
              // This is the trigger point for opening the notification list
              IconButton(
                icon: const Icon(Icons.notifications, color: Colors.white70),
                onPressed: _openNotificationPage,
              ),
              // This shows the notification count badge
              if (_notificationCount > 0)
                Positioned(
                  right: 10,
                  top: 10,
                  child: CircleAvatar(
                    radius: 8,
                    backgroundColor: Colors.red,
                    child: Text(
                      _notificationCount.toString(),
                      style: const TextStyle(fontSize: 10, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white70),
            onPressed: () async {
              await fb_auth.FirebaseAuth.instance.signOut();
              await GoogleSignIn().signOut();
            },
          ),
        ],
      ),
      body: _buildBody(context),
    );
  }

  // ---- Rest of your UI methods ---- //

  Widget _buildBody(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _headerBanner(),
          const SizedBox(height: 25),

          Text("Quick Access",
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white)),
          const SizedBox(height: 15),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _actionCard(Icons.report, "Report", Colors.orangeAccent,
                  const ReportPetPage()),
              _actionCard(Icons.pets, "Pet List", Colors.tealAccent,
                  const PetListPage()),
              _actionCard(Icons.person, "Profile", Colors.blueAccent,
                  const ProfilePage()),
            ],
          ),

          const SizedBox(height: 30),
          Text("Featured Pets",
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white)),
          const SizedBox(height: 10),

          _featuredPetsGrid(),
        ],
      ),
    );
  }

  Widget _headerBanner() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF7B61FF), Color(0xFFB388FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Expanded(
            child: Text(
              "The best platform to rescue and rehome pets!",
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Replaced Image.asset with an Icon for single-file compilation compatibility
          const Icon(Icons.favorite_border, size: 50, color: Colors.white70),
        ],
      ),
    );
  }

  Widget _actionCard(IconData icon, String title, Color color, Widget page) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
            context, MaterialPageRoute(builder: (_) => page));
      },
      child: Container(
        width: 100,
        height: 110,
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.4)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              backgroundColor: color,
              radius: 24,
              child: Icon(icon, color: Colors.black, size: 26),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w500,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _featuredPetsGrid() {
    // Note: I've added a query parameter to the images to avoid errors with some platforms
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      children: [
        _petCard("https://images.unsplash.com/photo-1558788353-f76d92427f16?auto=format&fit=crop&w=400&q=80",
            "Bella"),
        _petCard("https://images.unsplash.com/photo-1592194996308-7b43878e84a6?auto=format&fit=crop&w=400&q=80",
            "Luna"),
        _petCard("https://images.unsplash.com/photo-1759914915166-01963ecc1ea1?auto=format&fit=crop&w=400&q=80",
            "Charlie"),
        _petCard("https://images.unsplash.com/photo-1543852786-1cf6624b9987?auto=format&fit=crop&w=400&q=80",
            "Max"),
      ],
    );
  }

  Widget _petCard(String imageUrl, String name) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2A),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius:
            const BorderRadius.vertical(top: Radius.circular(16)),
            child: CachedNetworkImage(
              imageUrl: imageUrl,
              height: 100,
              width: double.infinity,
              fit: BoxFit.cover,
              // Added placeholders for better UI stability during loading
              placeholder: (context, url) => Container(height: 100, color: Colors.grey.shade800),
              errorWidget: (context, url, error) => const Icon(Icons.error, color: Colors.red),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              name,
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}