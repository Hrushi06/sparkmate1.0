import 'package:flutter/material.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sparkmate/theme/app_colors.dart';

class NearbyMapScreen extends StatefulWidget {
  const NearbyMapScreen({super.key});

  @override
  State<NearbyMapScreen> createState() => _NearbyMapScreenState();
}

class _NearbyMapScreenState extends State<NearbyMapScreen> {
  final currentUser = FirebaseAuth.instance.currentUser!;
  Position? myPosition;
  List<Map<String, dynamic>> nearbyUsers = [];
  List<Map<String, dynamic>> nearbyEvents = [];
  bool isLoading = true;
  final mapController = MapController();

  @override
  void initState() {
    super.initState();
    initMap();
  }

  Future<void> initMap() async {
    setState(() => isLoading = true);
    try {
      // Get location permission
      LocationPermission permission =
          await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  "Location permission denied. Enable in settings."),
            ),
          );
        }
        setState(() => isLoading = false);
        return;
      }

      // Get current position
      myPosition = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      // Save my location to Firestore
      await FirebaseFirestore.instance
          .collection("users")
          .doc(currentUser.uid)
          .update({
        // Rounded to ~1 km so other users can't pinpoint you.
        "latitude": Backend.coarse(myPosition!.latitude),
        "longitude": Backend.coarse(myPosition!.longitude),
        "locationUpdatedAt": FieldValue.serverTimestamp(),
      });

      // Load nearby users
      await loadNearbyUsers();
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  Future<void> loadNearbyUsers() async {
    if (myPosition == null) return;

    final usersSnap = await FirebaseFirestore.instance
        .collection("users")
        .where("latitude", isNotEqualTo: null)
        .limit(50)
        .get();

    final blocked = await MatchService().getBlockedUserIds(currentUser.uid);
    List<Map<String, dynamic>> users = [];

    for (var doc in usersSnap.docs) {
      if (doc.id == currentUser.uid) continue;
      final data = doc.data();
      if (data["latitude"] == null || data["longitude"] == null) {
        continue;
      }

      final settings = data["settings"] as Map<String, dynamic>?;
      if (settings != null && settings["isLocationHidden"] == true) {
        continue;
      }
      if (data["isGhostMode"] == true || blocked.contains(doc.id)) continue;

      final distance = Geolocator.distanceBetween(
        myPosition!.latitude,
        myPosition!.longitude,
        (data["latitude"] as num).toDouble(),
        (data["longitude"] as num).toDouble(),
      );

      // Show users within 50km
      if (distance <= 50000) {
        users.add({...data, "uid": doc.id, "distance": distance});
      }
    }
    
    // There's no events backend yet, so no events are shown (the old
    // version placed two made-up events next to the user).
    final events = <Map<String, dynamic>>[];

    setState(() {
      nearbyUsers = users;
      nearbyEvents = events;
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        title: Text(
          "Nearby People 📍",
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
        ),
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.textPrimary(context),
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: Icon(Icons.refresh,
                color: AppColors.themePrimary(context)),
            onPressed: initMap,
          ),
        ],
      ),
      body: isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                      color: AppColors.themePrimary(context)),
                  const SizedBox(height: 16),
                  Text("Finding people nearby...",
                      style: TextStyle(color: AppColors.textSecondary(context))),
                ],
              ),
            )
          : myPosition == null
              ? _buildLocationError()
              : Stack(
                  children: [
                    FlutterMap(
                      mapController: mapController,
                      options: MapOptions(
                        initialCenter: LatLng(
                          myPosition!.latitude,
                          myPosition!.longitude,
                        ),
                        initialZoom: 12,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName:
                              'com.sparkmate.app',
                        ),
                        MarkerLayer(
                          markers: [
                            // My location marker
                            Marker(
                              point: LatLng(
                                myPosition!.latitude,
                                myPosition!.longitude,
                              ),
                              width: 50,
                              height: 50,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppColors.themePrimary(context),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: AppColors.surface(context),
                                      width: 3),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.themePrimary(context)
                                          .withOpacity(0.4),
                                      blurRadius: 8,
                                    )
                                  ],
                                ),
                                child: const Icon(
                                  Icons.person,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                            ),
                            // Other users markers
                            ...nearbyUsers.map((user) {
                              return Marker(
                                point: LatLng(
                                  (user["latitude"] as num).toDouble(),
                                  (user["longitude"] as num).toDouble(),
                                ),
                                width: 50,
                                height: 50,
                                child: GestureDetector(
                                  onTap: () =>
                                      _showUserCard(user),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: AppColors.surface(context),
                                          width: 2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withOpacity(0.2),
                                          blurRadius: 4,
                                        )
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: user["photoUrl"] !=
                                              null
                                          ? CachedNetworkImage(
                                              imageUrl:
                                                  user["photoUrl"],
                                              fit: BoxFit.cover,
                                            )
                                          : Container(
                                              color: AppColors.themePrimaryLight(context),
                                              child: const Icon(
                                                Icons.person,
                                                color: Colors.white,
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                            // Event markers
                            ...nearbyEvents.map((event) {
                              return Marker(
                                point: LatLng(
                                  event["latitude"],
                                  event["longitude"],
                                ),
                                width: 50,
                                height: 50,
                                child: GestureDetector(
                                  onTap: () => _showEventCard(event),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: AppColors.themePrimary(context),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: AppColors.surface(context), width: 2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.themePrimary(context).withOpacity(0.5),
                                          blurRadius: 8,
                                        )
                                      ],
                                    ),
                                    child: const Icon(Icons.celebration, color: Colors.white, size: 24),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ],
                    ),

                    // User count banner
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.surface(context),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  Colors.black.withOpacity(0.1),
                              blurRadius: 8,
                            )
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.people,
                                color: AppColors.themePrimary(context)),
                            const SizedBox(width: 8),
                            Text(
                              "${nearbyUsers.length} people near you",
                              style: TextStyle(
                                  fontWeight: FontWeight.w500, color: AppColors.textPrimary(context)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  void _showUserCard(Map<String, dynamic> user) {
    final distanceKm =
        ((user["distance"] as double) / 1000).toStringAsFixed(1);

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Container(
        color: AppColors.surface(context),
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            ClipOval(
              child: SizedBox(
                width: 70,
                height: 70,
                child: user["photoUrl"] != null
                    ? CachedNetworkImage(
                        imageUrl: user["photoUrl"],
                        fit: BoxFit.cover,
                      )
                    : Container(
                        color: AppColors.themePrimaryLight(context),
                        child: Icon(Icons.person,
                            color: AppColors.themePrimary(context), size: 36),
                      ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        "${user["name"] ?? "User"}, ${user["age"] ?? ""}",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary(context),
                        ),
                      ),
                      if (user["verificationStatus"] ==
                          "verified")
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(Icons.verified,
                              color: AppColors.verified,
                              size: 18),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.location_on,
                          size: 14, color: AppColors.themePrimary(context)),
                      const SizedBox(width: 4),
                      Text(
                        "$distanceKm km away",
                        style: TextStyle(
                            color: AppColors.textSecondary(context), fontSize: 13),
                      ),
                    ],
                  ),
                  if ((user["bio"] ?? "").isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        user["bio"],
                        style: TextStyle(
                            color: AppColors.textSecondary(context), fontSize: 13),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEventCard(Map<String, dynamic> event) {
    final distanceKm =
        ((event["distance"] as double) / 1000).toStringAsFixed(1);

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Container(
        color: AppColors.surface(context),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.themePrimary(context).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.celebration, color: AppColors.themePrimary(context), size: 32),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event["title"],
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.location_on, size: 14, color: AppColors.themePrimary(context)),
                          const SizedBox(width: 4),
                          Text(
                            "$distanceKm km away",
                            style: TextStyle(color: AppColors.textSecondary(context), fontSize: 13),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              event["description"],
              style: TextStyle(color: AppColors.textPrimary(context), fontSize: 15, height: 1.5),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.themePrimary(context),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text("Join Event", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.location_off,
              size: 80, color: AppColors.textTertiary(context)),
          const SizedBox(height: 16),
          Text(
            "Location unavailable",
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
          ),
          const SizedBox(height: 8),
          Text(
            "Please enable location permission\nto see nearby people.",
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary(context)),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.themePrimary(context),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: initMap,
            child: const Text("Try Again", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}