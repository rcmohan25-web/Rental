import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:url_launcher/url_launcher.dart';

/// Build 1.4: an OpenStreetMap map with the Rental pin (navy, hot-pink dot). Tiles from
/// tile.openstreetmap.org with the app's own user agent, as OSM's tile policy asks; no API key.
class DeliveryMap extends StatelessWidget {
  const DeliveryMap({
    required this.latitude,
    required this.longitude,
    this.height = 180,
    this.onTap,
    this.mapController,
    super.key,
  });

  final double latitude;
  final double longitude;
  final double height;

  /// When set, a tap moves the pin (the address picker).
  final void Function(double latitude, double longitude)? onTap;
  final MapController? mapController;

  @override
  Widget build(BuildContext context) {
    final pin = LatLng(latitude, longitude);
    final tap = onTap;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radius),
      child: SizedBox(
        height: height,
        child: FlutterMap(
          mapController: mapController,
          options: MapOptions(
            initialCenter: pin,
            initialZoom: 16,
            interactionOptions: InteractionOptions(
              flags: tap == null
                  ? InteractiveFlag.none
                  : InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onTap: tap == null
                ? null
                : (_, point) => tap(point.latitude, point.longitude),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: AppConstants.androidPackageId,
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: pin,
                  width: 44,
                  height: 44,
                  alignment: Alignment.topCenter,
                  child: const Icon(
                    Icons.location_on,
                    size: 44,
                    color: BrandColors.hotPink,
                  ),
                ),
              ],
            ),
            // OpenStreetMap credit (required by the tile policy). A plain overlay: flutter_map's
            // RichAttributionWidget is deprecated.
            const Align(
              alignment: Alignment.bottomRight,
              child: ColoredBox(
                color: BrandColors.surface,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(
                    '© OpenStreetMap contributors',
                    style:
                        TextStyle(fontSize: 11, color: BrandColors.textMuted),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens Google Maps directions to a pin (a plain link: the Maps app or the browser, no API key).
Future<void> openGoogleMapsDirections(
  BuildContext context,
  double latitude,
  double longitude,
) async {
  final uri = Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': '$latitude,$longitude',
  });
  final messenger = ScaffoldMessenger.of(context);
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Google Maps could not be opened.')),
    );
  }
}

/// "See on Google Maps" button.
class GoogleMapsButton extends StatelessWidget {
  const GoogleMapsButton({
    required this.latitude,
    required this.longitude,
    super.key,
  });

  final double latitude;
  final double longitude;

  @override
  Widget build(BuildContext context) => SecondaryButton(
        label: 'See on Google Maps',
        icon: Icons.directions,
        onPressed: () =>
            unawaited(openGoogleMapsDirections(context, latitude, longitude)),
      );
}
