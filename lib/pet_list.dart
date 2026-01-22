// Part 1 of 3
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart'; // date formatting
import 'package:url_launcher/url_launcher.dart';

class PetListPage extends StatefulWidget {
  const PetListPage({super.key});

  @override
  State<PetListPage> createState() => _PetListPageState();
}

class _PetListPageState extends State<PetListPage> with TickerProviderStateMixin {
  // Database reference setup (using the provided URL for continuity)
  final DatabaseReference _dbRef = FirebaseDatabase.instanceFor(
    app: FirebaseDatabase.instance.app,
    databaseURL: 'https://tailtrack-6202b-default-rtdb.firebaseio.com/',
  ).ref('pets');

  List<Map<String, dynamic>> _petList = [];
  List<Map<String, dynamic>> _filteredPetList = [];
  bool _loading = true;
  bool _showFilters = true; // State for filter panel visibility

  String _selectedStatus = 'All';
  String _selectedType = 'All';
  String _searchQuery = '';

  // UPDATED: Added 'Available for Adoption' and 'Injured' to the status filter list
  final List<String> _statuses = ['All', 'Lost', 'Found', 'Stray', 'Available for Adoption', 'Injured or Met with Accident'];
  final List<String> _types = ['All', 'Dog', 'Cat', 'Bird', 'Other'];
  // Removed final List<String> _locations = ['All'];

  late final ScrollController _scrollController;
  late final AnimationController _listAnimController;
  late final AnimationController _filterAnimController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _listAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _filterAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    // Initial filter panel state
    if (_showFilters) {
      _filterAnimController.forward();
    }
    _fetchPets();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _listAnimController.dispose();
    _filterAnimController.dispose();
    super.dispose();
  }

  // --- Data Fetching and Filtering ---

  Future<void> _fetchPets() async {
    setState(() => _loading = true);
    try {
      final snapshot = await _dbRef.get();
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        final pets = data.entries.map((e) {
          return {
            'id': e.key,
            ...Map<String, dynamic>.from(e.value),
          };
        }).toList();

        // Removed location gathering logic

        setState(() {
          _petList = pets.reversed.toList();
          // Removed location list update
        });
        _applyFilters();

        _loading = false;
        _listAnimController.forward(from: 0.0);
      } else {
        setState(() {
          _petList = [];
          _filteredPetList = [];
          _loading = false;
        });
      }
    } catch (e) {
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error fetching pets: $e')));
    }
  }

  void _applyFilters() {
    final q = _searchQuery.toLowerCase().trim();
    setState(() {
      _filteredPetList = _petList.where((pet) {
        final matchesStatus = _selectedStatus == 'All' ||
            (pet['status']?.toString().toLowerCase() ==
                _selectedStatus.toLowerCase());
        final matchesType = _selectedType == 'All' ||
            (pet['pet_type']?.toString().toLowerCase() ==
                _selectedType.toLowerCase());

        // Location matching is now solely part of matchesSearch
        final matchesSearch = q.isEmpty ||
            (pet['pet_name']?.toString().toLowerCase().contains(q) ?? false) ||
            (pet['location']?.toString().toLowerCase().contains(q) ?? false);

        // Removed matchesLocation check
        return matchesStatus && matchesType && matchesSearch;
      }).toList();
    });
  }

  void _clearFilters() {
    setState(() {
      _selectedStatus = 'All';
      _selectedType = 'All';
      // Removed _selectedLocation = 'All';
      _searchQuery = '';
      _filteredPetList = List.from(_petList);
    });
  }

  // --- Helper Functions ---

  Color _statusColor(String status) {
    switch (status) {
      case 'Available for Adoption':
        return Colors.cyanAccent;
      case 'Injured or Met with Accident':
        return Colors.yellowAccent.shade700;
      case 'Lost':
        return Colors.redAccent;
      case 'Found':
        return Colors.greenAccent;
      case 'Stray':
        return Colors.orangeAccent;
      default:
        return Colors.blueAccent;
    }
  }

  String _formatDate(dynamic createdAt) {
    if (createdAt == null) return 'Unknown';
    try {
      final dt = DateTime.parse(createdAt.toString());
      return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
    } catch (_) {
      return createdAt.toString();
    }
  }

  Future<void> _openMaps(double lat, double lng, String? label) async {
    final query = Uri.encodeComponent('${lat.toString()},${lng.toString()}');
    final googleMapsUrl = Uri.parse('http://maps.google.com/maps?q=$query');

    if (await canLaunchUrl(googleMapsUrl)) {
      await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open map application.')));
    }
  }

  // NEW: Icon based on status (overrides pet type icon if specific status applies)
  IconData _getIconForStatus(String status) {
    if (status == 'Injured or Met with Accident') {
      return Icons.healing; // Icon for injury
    }
    if (status == 'Available for Adoption') {
      return Icons.favorite; // Icon for adoption/love
    }
    // Default to the generic pet icon
    return Icons.pets;
  }

  // OLD: Icon based on pet type (now simplified)
  IconData _getPetIcon(String type) {
    switch (type.toLowerCase()) {
      case 'dog':
        return Icons.pets;
      case 'cat':
        return Icons.pets;
      case 'bird':
        return Icons.tag_faces;
      default:
        return Icons.pets;
    }
  }

  // --- UI Builders ---

  Widget _buildFilterChips() {
    return SizeTransition(
      sizeFactor: CurvedAnimation(parent: _filterAnimController, curve: Curves.easeInOut),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.deepPurple.shade900.withOpacity(0.3),
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Status choice chips
            SizedBox(
              height: 40,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _statuses.length,
                itemBuilder: (context, index) {
                  final s = _statuses[index];
                  final selected = _selectedStatus == s;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      selectedColor: Colors.purpleAccent,
                      backgroundColor: Colors.white.withOpacity(0.05),
                      label: Text(s,
                          style: TextStyle(
                              color: selected ? Colors.black : Colors.white,
                              fontWeight: selected ? FontWeight.bold : FontWeight.w500)),
                      selected: selected,
                      onSelected: (_) {
                        setState(() => _selectedStatus = s);
                        _applyFilters();
                      },
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),

            // Row 2: Type chips (Now takes full width)
            SizedBox(
              height: 40,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _types.length,
                itemBuilder: (context, index) {
                  final t = _types[index];
                  final selected = _selectedType == t;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      checkmarkColor: Colors.black,
                      selectedColor: Colors.deepPurpleAccent.withOpacity(0.9),
                      backgroundColor: Colors.white.withOpacity(0.05),
                      selected: selected,
                      label: Text(t,
                          style: TextStyle(
                              color: selected ? Colors.white : Colors.white70)),
                      onSelected: (_) {
                        setState(() => _selectedType = t);
                        _applyFilters();
                      },
                    ),
                  );
                },
              ),
            ),
            // Removed Location Dropdown row
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBox() {
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 12, top: 10, bottom: 10),
      color: Colors.transparent,
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.deepPurpleAccent.withOpacity(0.2)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search, color: Colors.white70),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                          hintText: 'Search by name or location',
                          hintStyle: TextStyle(color: Colors.white54),
                          border: InputBorder.none),
                      onChanged: (v) {
                        _searchQuery = v;
                        _applyFilters();
                      },
                      onTap: () {
                        // Show filters when the user starts searching
                        if (!_showFilters) {
                          setState(() => _showFilters = true);
                          _filterAnimController.forward();
                        }
                      },
                    ),
                  ),
                  if (_searchQuery.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _searchQuery = '';
                          _applyFilters();
                        });
                      },
                      child: const Icon(Icons.clear, color: Colors.white54),
                    )
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Filter Toggle Button
          InkWell(
            onTap: () {
              setState(() {
                _showFilters = !_showFilters;
                if (_showFilters) {
                  _filterAnimController.forward();
                } else {
                  _filterAnimController.reverse();
                }
              });
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _showFilters ? Colors.purpleAccent : Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _showFilters ? Icons.filter_list_off : Icons.filter_list,
                color: _showFilters ? Colors.black : Colors.white70,
              ),
            ),
          ),
        ],
      ),
    );
  }


  Widget _buildActionIcon(IconData icon, dynamic data, {required bool isCall, Map<String, dynamic>? pet}) {
    final bool enabled = isCall ? (data as String).isNotEmpty : (data != null);

    return IconButton(
      icon: Icon(icon, color: enabled ? Colors.white : Colors.white24, size: 24),
      onPressed: enabled
          ? () async {
        if (isCall) {
          final telUrl = Uri.parse('tel:$data');
          if (await canLaunchUrl(telUrl)) {
            await launchUrl(telUrl);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not launch call app')));
          }
        } else if (pet != null && data is LatLng) {
          _openMapFullScreen(data, pet);
        }
      }
          : null, // Disable onPressed if not enabled
    );
  }


  Widget _buildPetCard(Map<String, dynamic> pet, int index) {
    final imageUrl = (pet['image_url'] ?? '').toString();
    final status = (pet['status'] ?? 'Unknown').toString();
    final petType = (pet['pet_type'] ?? 'Not specified').toString();
    final color = _statusColor(status);

    final createdAt = pet['createdAt'];
    final formattedDate = _formatDate(createdAt);

    final double? lat = pet['latitude'] != null
        ? double.tryParse(pet['latitude'].toString())
        : null;
    final double? lng = pet['longitude'] != null
        ? double.tryParse(pet['longitude'].toString())
        : null;
    final LatLng? location = (lat != null && lng != null) ? LatLng(lat, lng) : null;

    final card = GestureDetector(
      onTap: () => _openDetails(pet),
      child: Container(
        // Use responsive padding for horizontal margin
        margin: EdgeInsets.symmetric(vertical: 10, horizontal: MediaQuery.of(context).size.width * 0.03),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          // Modern, lifted look with strong shadow
          gradient: LinearGradient(
            colors: [const Color(0xFF1E1E2A), const Color(0xFF0F0F1A)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: Colors.deepPurpleAccent.withOpacity(0.15), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.7),
              blurRadius: 25,
              offset: const Offset(0, 15),
            )
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // IMAGE + badge
              Stack(
                children: [
                  imageUrl.isNotEmpty
                      ? SizedBox(
                    height: 220,
                    width: double.infinity,
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      loadingBuilder: (ctx, child, progress) {
                        if (progress == null) return child;
                        return Container(
                          color: Colors.grey.shade900,
                          child: const Center(
                            child: CircularProgressIndicator(color: Colors.deepPurpleAccent),
                          ),
                        );
                      },
                      errorBuilder: (_, __, ___) => Container(
                        color: Colors.grey.shade900,
                        height: 220,
                        child: const Center(child: Icon(Icons.image_not_supported, color: Colors.white54, size: 44)),
                      ),
                    ),
                  )
                      : Container(
                    height: 220,
                    width: double.infinity,
                    color: Colors.deepPurple.shade900,
                    child: const Center(child: Icon(Icons.pets, color: Colors.purpleAccent, size: 44)),
                  ),

                  // status badge (top-left)
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.95),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(color: color.withOpacity(0.5), blurRadius: 10, offset: const Offset(0, 4))
                        ],
                      ),
                      child: Row(
                        children: [
                          // USING the new status icon utility
                          Icon(_getIconForStatus(status), color: Colors.white, size: 16),
                          const SizedBox(width: 8),
                          Text(status, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),

                  // date pill (bottom-right)
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: Colors.black.withOpacity(0.6), borderRadius: BorderRadius.circular(10)),
                      child: Text(formattedDate.split(',').first, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ),
                  ),
                ],
              ),

              // DETAILS area
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // title
                  Text(pet['pet_name'] ?? 'Unknown Pet', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 10),

                  // location
                  Row(
                    children: [
                      const Icon(Icons.location_on, color: Colors.purpleAccent, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          pet['location'] ?? "No location provided",
                          style: const TextStyle(color: Colors.white70, fontSize: 14),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // contact + actions
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible( // Ensures the contact info doesn't overflow
                          child: Row(
                              children: [
                                const Icon(Icons.phone, color: Colors.tealAccent, size: 18),
                                const SizedBox(width: 8),
                                Expanded( // Necessary for Text inside Flexible/Row combination
                                  child: Text(
                                    pet['contact'] ?? "No contact",
                                    style: const TextStyle(color: Colors.white70, fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                )
                              ]
                          ),
                        ),
                        Row(
                          children: [
                            // IconButton to call
                            _buildActionIcon(Icons.call, pet['contact']?.toString() ?? '', isCall: true),
                            // IconButton to open map in full screen
                            _buildActionIcon(Icons.map, location, isCall: false, pet: pet),
                          ],
                        )
                      ]),

                  const SizedBox(height: 16),
                  // map preview (fixed height to prevent overflow)
                  if (location != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AspectRatio( // THIS IS THE PRIMARY FIX FOR RENDERFLEX OVERFLOW
                        aspectRatio: 1.5, // Fixed aspect ratio
                        child: GestureDetector(
                          onTap: () => _openMaps(location.latitude, location.longitude, pet['pet_name']),
                          child: GoogleMap(
                            initialCameraPosition: CameraPosition(target: location, zoom: 14),
                            markers: { Marker(markerId: MarkerId('m_${pet['id'] ?? index}'), position: location) },
                            zoomControlsEnabled: false,
                            myLocationButtonEnabled: false,
                            // Set gestureRecognizers to consume vertical scrolls on the map itself
                            gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                              Factory<OneSequenceGestureRecognizer>(() => VerticalDragGestureRecognizer()),
                            },
                            mapType: MapType.normal,
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      height: 80,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(12)),
                      child: Text('Location data not available', style: TextStyle(color: Colors.white.withOpacity(0.5))),
                    ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );

    // animation: slide + fade + stagger
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 480 + (index % 8) * 40),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final opacity = value;
        final y = (1 - value) * 18;
        return Opacity(opacity: opacity, child: Transform.translate(offset: Offset(0, y), child: child));
      },
      child: card,
    );
  }

  void _openDetails(Map<String, dynamic> pet) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF121212),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      isScrollControlled: true,
      builder: (_) {
        return DraggableScrollableSheet(
          expand: false,
          minChildSize: 0.35,
          initialChildSize: 0.75,
          maxChildSize: 0.95,
          builder: (context, controller) {
            // Apply horizontal padding using media query for responsiveness
            final screenWidth = MediaQuery.of(context).size.width;
            final horizontalPadding = screenWidth * 0.05;

            return SingleChildScrollView(
              controller: controller,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // TITLE ROW
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pet['pet_name'] ?? 'Unknown',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                              color: _statusColor(pet['status'] ?? '').withOpacity(0.2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _statusColor(pet['status'] ?? ''), width: 1)),
                          child: Text(
                            pet['status'] ?? '',
                            style: TextStyle(
                                color: _statusColor(pet['status'] ?? ''),
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // IMAGE
                    if ((pet['image_url'] ?? '').toString().isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.network(
                          pet['image_url'],
                          height: 250,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),

                    const SizedBox(height: 20),

                    // DETAILS CARDS
                    _buildDetailCard(Icons.pets, 'Type', pet['pet_type'] ?? '—'),
                    _buildDetailCard(Icons.phone, 'Contact', pet['contact'] ?? '—'),
                    _buildDetailCard(Icons.location_on, 'Location', pet['location'] ?? '—'),
                    _buildDetailCard(Icons.calendar_today, 'Reported', _formatDate(pet['createdAt'])),

                    const SizedBox(height: 20),

                    // DESCRIPTION
                    if ((pet['description'] ?? '').toString().trim().isNotEmpty) ...[
                      const Text(
                        "Detailed Description",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Divider(color: Colors.white10),
                      Text(
                        pet['description'],
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 15,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    // ACTION BUTTONS
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.tealAccent.shade700,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: () {
                              final contact = pet['contact']?.toString() ?? '';
                              if (contact.isNotEmpty) {
                                launchUrl(Uri.parse('tel:$contact'), mode: LaunchMode.externalApplication);
                              }
                            },
                            icon: const Icon(Icons.call, size: 20),
                            label: const Text('Call Contact'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.deepPurpleAccent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close, size: 20),
                            label: const Text('Close'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDetailCard(IconData icon, String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start, // Align to top for multi-line text
        children: [
          Icon(icon, color: Colors.purpleAccent, size: 24),
          const SizedBox(width: 15),
          Expanded( // <-- THE OVERFLOW FIX! Forces the column to take remaining space
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  softWrap: true, // Allows wrapping
                  // Removed 'overflow: TextOverflow.visible' to rely on softWrap and Expanded
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openMapFullScreen(LatLng location, Map<String, dynamic> pet) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(
      appBar: AppBar(title: Text(pet['pet_name'] ?? 'Location'), backgroundColor: Colors.deepPurple.shade700),
      body: GoogleMap(initialCameraPosition: CameraPosition(target: location, zoom: 15), markers: { Marker(markerId: const MarkerId('full'), position: location) }),
    )));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E0E1A),
      appBar: AppBar(
        title: const Text('Reported Pets'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.clear_all, color: Colors.white70),
            onPressed: _clearFilters,
            tooltip: 'Clear all filters',
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: () async {
              await _fetchPets();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('List refreshed')));
            },
            tooltip: 'Refresh list',
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Box and Filter Toggle
          _buildSearchBox(),
          // Collapsible Filters
          _buildFilterChips(),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Colors.deepPurpleAccent))
                : _filteredPetList.isEmpty
                ? const Center(child: Text('No pet reports found matching filters', style: TextStyle(color: Colors.white70, fontSize: 18)))
                : RefreshIndicator(
              onRefresh: _fetchPets,
              color: Colors.deepPurpleAccent,
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                            (context, index) {
                          final pet = _filteredPetList[index];
                          return _buildPetCard(pet, index);
                        },
                        childCount: _filteredPetList.length,
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 30)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}