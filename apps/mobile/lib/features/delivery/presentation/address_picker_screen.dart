import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../item_details/application/booking_error_messages.dart';
import '../application/delivery_providers.dart';
import 'widgets/delivery_map.dart';

/// Build 1.4: the delivery address with a pin on the map. With [bookingId] it sets that booking's
/// delivery address (and can save it as the default); without it, it edits the saved address (Profile).
/// Owner: Smaran (built by Mohan).
class AddressPickerScreen extends ConsumerStatefulWidget {
  const AddressPickerScreen({this.bookingId, super.key});

  final String? bookingId;

  @override
  ConsumerState<AddressPickerScreen> createState() =>
      _AddressPickerScreenState();
}

class _AddressPickerScreenState extends ConsumerState<AddressPickerScreen> {
  final _address = TextEditingController();
  final _note = TextEditingController();
  final _map = MapController();
  double _lat = kathmanduLat;
  double _lng = kathmanduLng;
  bool _pinned = false;
  bool _saveDefault = true;
  bool _busy = false;
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(deliveryRepositoryProvider);
    try {
      DeliveryAddress? start;
      final booking = widget.bookingId;
      if (booking != null) {
        start = (await repo.bookingDelivery(booking)).address;
      }
      start ??= await repo.myAddress();
      if (!mounted) return;
      if (start != null) {
        _address.text = start.address;
        _note.text = start.note ?? '';
        _lat = start.latitude;
        _lng = start.longitude;
        _pinned = true;
      }
    } catch (_) {
      // Start empty on the map of Kathmandu.
    }
    if (mounted) setState(() => _loaded = true);
  }

  @override
  void dispose() {
    _address.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final text = _address.text.trim();
    if (text.length < 5) {
      setState(() => _error = 'Please write the address (at least 5 letters).');
      return;
    }
    if (!_pinned || !DeliveryAddress.pinIsValid(_lat, _lng)) {
      setState(() => _error = 'Please tap the map on your door.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final address = DeliveryAddress(
      address: text,
      latitude: double.parse(_lat.toStringAsFixed(6)),
      longitude: double.parse(_lng.toStringAsFixed(6)),
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    );
    try {
      final repo = ref.read(deliveryRepositoryProvider);
      final booking = widget.bookingId;
      if (booking == null) {
        await repo.saveMyAddress(address);
      } else {
        await repo.setBookingDelivery(
          booking,
          address,
          saveAsDefault: _saveDefault,
        );
      }
      ref.invalidate(myAddressProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Delivery address saved.')),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyBookingError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Delivery address')),
      body: !_loaded
          ? const LoadingView()
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(HonestyTexts.deliveryByRenter),
                  const SizedBox(height: 12),
                  DeliveryMap(
                    latitude: _lat,
                    longitude: _lng,
                    height: 300,
                    mapController: _map,
                    onTap: (lat, lng) => setState(() {
                      _lat = lat;
                      _lng = lng;
                      _pinned = true;
                      _error = null;
                    }),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _pinned
                        ? 'Pin: ${_lat.toStringAsFixed(5)}, '
                            '${_lng.toStringAsFixed(5)}. Tap again to move it.'
                        : 'Tap the map on your door to place the pin.',
                    style: const TextStyle(color: BrandColors.textMuted),
                  ),
                  const Text(
                    HonestyTexts.mapPinApproximate,
                    style:
                        TextStyle(color: BrandColors.textMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Address',
                    controller: _address,
                    helperText: 'House, street, tole and city, for example '
                        '"House 12, Jhamsikhel, Lalitpur".',
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Note for the Renter (optional)',
                    controller: _note,
                    helperText: 'For example "Blue gate, call on arrival".',
                  ),
                  if (widget.bookingId != null)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _saveDefault,
                      onChanged: (v) =>
                          setState(() => _saveDefault = v ?? true),
                      title: const Text('Also save as my address'),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: const TextStyle(color: BrandColors.danger),
                    ),
                  ],
                  const SizedBox(height: 16),
                  PrimaryButton(
                    label: 'Save address',
                    loading: _busy,
                    onPressed: _save,
                  ),
                ],
              ),
            ),
    );
  }
}
