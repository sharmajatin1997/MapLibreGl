
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: MapDemoScreen(),
    );
  }
}

class MapDemoScreen extends StatefulWidget {
  const MapDemoScreen({super.key});

  @override
  State<MapDemoScreen> createState() => _MapDemoScreenState();
}

class _MapDemoScreenState extends State<MapDemoScreen> {
  MaplibreMapController? controller;

  LatLng? currentLatLng;
  List<LatLng> routePoints = [];

  double? distanceKm;
  int? carTimeMin;
  int? bikeTimeMin;

  bool isDarkMode = false;

  final LatLng destinationLatLng =
  const LatLng(28.6315, 77.2167);

  /// MAP STYLE
  String get mapStyle => isDarkMode
      ? "https://tiles.openfreemap.org/styles/dark"
      : "https://tiles.openfreemap.org/styles/liberty";

  /// ROUTE COLOR
  String get routeColor => isDarkMode ? "#FFFFFF" : "#000000";

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          /// ================= MAP =================
          MaplibreMap(
            key: ValueKey(mapStyle),
            styleString: mapStyle,
            initialCameraPosition: const CameraPosition(
              target: LatLng(0, 0),
              zoom: 2,
            ),
            myLocationEnabled: true,
            onMapCreated: _onMapCreated,
          ),

          /// ================= THEME BUTTON =================
          Positioned(
            top: 50,
            right: 16,
            child: InkWell(
              onTap: () {
                setState(() {
                  isDarkMode = !isDarkMode;
                });
              },
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 4,
                    )
                  ],
                ),
                child: Icon(
                  isDarkMode ? Icons.wb_sunny : Icons.dark_mode,
                  color: Colors.black,
                ),
              ),
            ),
          ),

          /// ================= BOTTOM CARD =================
          if (distanceKm != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 20,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 8,
                          )
                        ],
                      ),
                      child: Column(
                        children: [
                          _rowInfo(
                            Icons.route,
                            "Distance",
                            "${distanceKm!.toStringAsFixed(1)} km",
                          ),
                          const SizedBox(height: 8),
                          _rowInfo(
                            Icons.directions_car,
                            "Car ETA",
                            "$carTimeMin min",
                          ),
                          const SizedBox(height: 6),
                          _rowInfo(
                            Icons.two_wheeler,
                            "Bike ETA",
                            "$bikeTimeMin min",
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    children: [
                      _zoomBtn(Icons.add, () {
                        controller?.animateCamera(
                          CameraUpdate.zoomIn(),
                        );
                      }),
                      const SizedBox(height: 10),
                      _zoomBtn(Icons.remove, () {
                        controller?.animateCamera(
                          CameraUpdate.zoomOut(),
                        );
                      }),
                    ],
                  )
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ================= MAP CREATED =================

  Future<void> _onMapCreated(MaplibreMapController c) async {
    controller = c;

    if (currentLatLng == null) {
      await _moveToCurrentLocation();
    } else {
      await controller!.animateCamera(
        CameraUpdate.newLatLngZoom(currentLatLng!, 16),
      );
      await _drawUserMarker();
      await _drawRouteLine();
      await _drawDestinationMarker();
    }
  }

  // ================= LOCATION =================

  Future<void> _moveToCurrentLocation() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) return;

    final pos = await Geolocator.getCurrentPosition();

    currentLatLng = LatLng(pos.latitude, pos.longitude);

    await controller?.animateCamera(
      CameraUpdate.newLatLngZoom(currentLatLng!, 16),
    );

    await _drawUserMarker();
    await _drawRoute();
  }

  Future<void> _drawUserMarker() async {
    await controller?.addCircle(
      CircleOptions(
        geometry: currentLatLng!,
        circleRadius: 8,
        circleColor: "#1E88E5",
        circleStrokeWidth: 3,
        circleStrokeColor: "#FFFFFF",
      ),
    );
  }

  Future<void> _drawDestinationMarker() async {
    await controller?.addCircle(
      CircleOptions(
        geometry: destinationLatLng,
        circleRadius: 8,
        circleColor: "#E53935",
        circleStrokeWidth: 3,
        circleStrokeColor: "#FFFFFF",
      ),
    );
  }

  // ================= ROUTE =================

  Future<void> _drawRoute() async {
    final result =
    await _fetchRoute(currentLatLng!, destinationLatLng);

    routePoints = result["points"];

    setState(() {
      distanceKm = result["distanceKm"];
      carTimeMin = result["carTime"];
      bikeTimeMin = (carTimeMin! * 0.8).round();
    });

    await _drawRouteLine();
    await _drawDestinationMarker();
  }

  Future<void> _drawRouteLine() async {
    if (routePoints.isEmpty || controller == null) return;

    await controller!.addLine(
      LineOptions(
        geometry: routePoints,
        lineColor: routeColor, // 🔥 DARK=WHITE | LIGHT=BLACK
        lineWidth: 5,
        lineOpacity: 0.95,
      ),
    );
  }

  // ================= API =================

  Future<Map<String, dynamic>> _fetchRoute(
      LatLng start, LatLng end) async {
    final url =
        'https://router.project-osrm.org/route/v1/driving/'
        '${start.longitude},${start.latitude};'
        '${end.longitude},${end.latitude}'
        '?overview=full&geometries=geojson';

    final res = await http.get(Uri.parse(url));
    final data = json.decode(res.body);

    final route = data['routes'][0];
    final coords = route['geometry']['coordinates'] as List;

    return {
      "points": coords.map((c) => LatLng(c[1], c[0])).toList(),
      "distanceKm": route['distance'] / 1000,
      "carTime": (route['duration'] / 60).round(),
    };
  }

  // ================= UI =================

  Widget _rowInfo(IconData icon, String title, String value) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.blue),
        const SizedBox(width: 8),
        Text("$title:", style: const TextStyle(fontSize: 13)),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _zoomBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 3,
            ),
          ],
        ),
        child: Icon(icon),
      ),
    );
  }
}
