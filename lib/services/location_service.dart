import 'package:flutter/foundation.dart';
import 'package:sparkmate/services/backend.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class LocationService {
  static Future<Position?> getCurrentPosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Test if location services are enabled.
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return null;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return null;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      return null;
    } 

    return await Geolocator.getCurrentPosition();
  }

  static Future<String?> getCityName(Position position) async {
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        return "${place.locality ?? place.subAdministrativeArea}, ${place.administrativeArea}";
      }
    } catch (e) {
      debugPrint("Error getting city name: $e");
    }
    return null;
  }

  /// Saves the user's city and coarse coordinates. Returns false if the
  /// location couldn't be read (permission denied or services off).
  static Future<bool> updateUserLocation() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;

    final position = await getCurrentPosition();
    if (position == null) return false;
    final city = await getCityName(position);
    
    await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
      'location': city ?? 'Unknown Location',
      // Rounded to ~1 km so other users can't pinpoint you.
      'latitude': Backend.coarse(position.latitude),
      'longitude': Backend.coarse(position.longitude),
    }, SetOptions(merge: true));
    return true;
  }

  /// Calculates distance in miles between two coordinates
  static double calculateDistanceInMiles(double startLat, double startLng, double endLat, double endLng) {
    double distanceInMeters = Geolocator.distanceBetween(startLat, startLng, endLat, endLng);
    return distanceInMeters / 1609.34; // meters to miles
  }
}
