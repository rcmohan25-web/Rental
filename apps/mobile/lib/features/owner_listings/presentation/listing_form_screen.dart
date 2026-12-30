import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/id_gate.dart';
import '../../../shared/image_selector.dart';
import '../../../shared/marketplace_mode.dart';
import '../application/listing_error_messages.dart';
import '../application/listing_providers.dart';

const List<String> _conditions = ['Like new', 'Good', 'Fair'];

/// The parts of the form, in order. A new listing shows one at a time; editing shows them all.
const List<String> _steps = ['The item', 'Price', 'Place and rules'];

/// Add or edit a listing (1 to 5 photos, declared value, rules, pickup area).
/// Pass [itemId] to edit.
class ListingFormScreen extends ConsumerStatefulWidget {
  const ListingFormScreen({this.itemId, super.key});

  final String? itemId;

  @override
  ConsumerState<ListingFormScreen> createState() => _ListingFormScreenState();
}

class _ListingFormScreenState extends ConsumerState<ListingFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _declared = TextEditingController();
  final _price = TextEditingController();
  final _landmark = TextEditingController();
  final _address = TextEditingController();
  final _instructions = TextEditingController();
  final _rules = TextEditingController();
  // The Owner delivers; this fee goes to the Owner in full.
  final _deliveryFee = TextEditingController(text: '0');

  String? _category;
  String? _condition;
  Area? _area;
  List<ListingPhoto> _photos = [];
  ItemStatus? _status;

  /// The title of a published listing as it was. It is not checked again.
  String? _publishedTitle;
  bool _loading = false;
  bool _saving = false;
  String? _error;

  /// The part of [_steps] on the screen while adding a listing.
  int _step = 0;
  final _scroll = ScrollController();

  /// What was entered when the form opened, to know whether leaving loses something.
  late String _before;

  bool get _editing => widget.itemId != null;
  bool get _lastStep => _editing || _step == _steps.length - 1;

  String get _entered => [
        for (final c in _fields) c.text,
        _category,
        _condition,
        _area?.wire,
        for (final p in _photos) p.path ?? identityHashCode(p),
      ].join('\n');

  List<TextEditingController> get _fields => [
        _title,
        _description,
        _declared,
        _price,
        _landmark,
        _address,
        _instructions,
        _deliveryFee,
        _rules,
      ];

  @override
  void initState() {
    super.initState();
    _before = _entered;
    if (_editing) {
      _loading = true;
      Future<void>.microtask(_load);
    }
  }

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final listing = await ref
          .read(listingRepositoryProvider)
          .getMyListing(widget.itemId!);
      if (!mounted) return;
      final item = listing.item;
      final area = item.area;
      var landmark = item.pickupArea;
      if (area != null && landmark.toLowerCase().endsWith(area.wire)) {
        landmark = landmark
            .substring(0, landmark.length - area.label.length)
            .replaceAll(RegExp(r'[,\s]+$'), '');
      }
      setState(() {
        _title.text = item.title;
        _description.text = item.description;
        _declared.text = '${item.declaredValue}';
        _price.text = '${item.dailyPrice}';
        _landmark.text = landmark;
        _address.text = listing.exactAddress;
        _instructions.text = listing.pickupInstructions ?? '';
        _rules.text = item.rules ?? '';
        _deliveryFee.text = '${item.deliveryFee}';
        _category =
            kItemCategories.contains(item.category) ? item.category : null;
        _condition =
            _conditions.contains(item.condition) ? item.condition : null;
        _area = area;
        _photos = listing.photos;
        _status = item.status;
        if (item.status == ItemStatus.active) _publishedTitle = item.title;
        _loading = false;
        _before = _entered;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyListingError(e);
      });
    }
  }

  Future<void> _addPhoto() async {
    if (_photos.length >= AppConstants.maxListingPhotos) return;
    final source = await showModalBottomSheet<PhotoSource>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.of(sheet).pop(PhotoSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.of(sheet).pop(PhotoSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final photo = await ref.read(imageSelectorProvider).pick(source);
      if (photo == null || !mounted) return;
      setState(() => _photos = [..._photos, ListingPhoto.upload(photo)]);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = friendlyListingError(e));
    }
  }

  ListingInput? _input({required bool publish}) {
    if (!_formKey.currentState!.validate()) return null;
    final declared = parseNpr(_declared.text);
    final price = parseNpr(_price.text);
    final delivery = parseNpr(
      _deliveryFee.text.trim().isEmpty ? '0' : _deliveryFee.text,
    );
    if (delivery == null || delivery > Money.maxDeliveryFee) {
      setState(() => _error = 'Enter a delivery fee from 0 to 100,000.');
      return null;
    }
    if (_category == null ||
        _condition == null ||
        _area == null ||
        declared == null ||
        price == null) {
      setState(() => _error = 'Please fill in every required field.');
      return null;
    }
    if (publish && _photos.isEmpty) {
      _goTo(0, error: 'Add at least one photo to publish.');
      return null;
    }
    return ListingInput(
      title: _title.text,
      description: _description.text,
      category: _category!,
      condition: _condition!,
      declaredValue: declared,
      dailyPrice: price,
      pickupArea: '${_landmark.text.trim()}, ${_area!.label}',
      // The pick-up address is retired (the Owner delivers); an old one is kept as it is.
      exactAddress: _address.text,
      pickupInstructions: _instructions.text,
      rules: _rules.text,
      photos: _photos,
      publish: publish,
      deliveryFee: delivery,
    );
  }

  Future<void> _save({required bool publish}) async {
    if (_saving) return;
    setState(() => _error = null);
    final input = _input(publish: publish);
    if (input == null) return;
    // The ID gate: publishing needs an ID submitted. Drafts do not.
    if (publish && !await ensureIdSubmitted(context, ref)) return;
    setState(() => _saving = true);
    try {
      // Before the photos are uploaded. The database checks it again.
      if (publish && input.title.trim() != _publishedTitle) {
        final match = await _prohibitedMatch(input.title);
        if (!mounted) return;
        if (match != null) {
          _saving = false;
          _goTo(0, error: prohibitedItemText(match));
          return;
        }
      }
      final repository = ref.read(listingRepositoryProvider);
      if (_editing) {
        await repository.updateListing(widget.itemId!, input);
      } else {
        await repository.createListing(input);
      }
      ref.invalidate(myItemsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        successMessage(publish ? 'Listing saved.' : 'Draft saved.'),
      );
      context.go('/listings');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyListingError(e);
      });
    }
  }

  void _goTo(int step, {String? error}) {
    setState(() {
      _step = step;
      _error = error;
    });
    // A new part starts at the top; an error is above the buttons, at the end.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(error == null ? 0 : _scroll.position.maxScrollExtent);
    });
  }

  /// To the next part, once this one is complete. Says at once when the item may not be listed.
  Future<void> _next() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    if (_step == 0) {
      final match = await _prohibitedMatch(_title.text);
      if (!mounted) return;
      if (match != null) {
        setState(() => _error = prohibitedItemText(match));
        return;
      }
    }
    _goTo(_step + 1);
  }

  /// Back one part, or out of the form. Asks first when something would be lost.
  Future<void> _back() async {
    if (_saving) return;
    if (!_editing && _step > 0) return _goTo(_step - 1);
    if (!_loading && _entered != _before) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Leave without saving?'),
          content: const Text('What you entered here is lost.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: const Text('Stay'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: const Text('Leave'),
            ),
          ],
        ),
      );
      if (leave != true || !mounted) return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/listings');
    }
  }

  /// Null as well when the list cannot be loaded: the database has the last word.
  Future<ProhibitedMatch?> _prohibitedMatch(String title) async {
    try {
      return (await ref.read(prohibitedItemsProvider.future)).match(title);
    } catch (_) {
      return null;
    }
  }

  String? _required(String? v) =>
      (v ?? '').trim().isEmpty ? 'This field is required.' : null;

  String? _wholeNpr(String? v) {
    final n = parseNpr(v ?? '');
    return n == null || n < 1 ? 'Enter a whole number of NPR.' : null;
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the list loaded while the form is open.
    ref.watch(prohibitedItemsProvider);
    // Unknown counts as Managed Rental: that form has every field.
    final direct = ref.watch(marketplaceModeProvider).value?.mode ==
        MarketplaceMode.peerToPeer;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _back),
          title: Text(_editing ? 'Edit listing' : 'Add listing'),
        ),
        body: _loading
            ? const LoadingView(message: 'Loading listing')
            : SafeArea(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < _steps.length; i++)
                          if (_editing || i == _step) ...[
                            if (!_editing)
                              _StepHeader(step: i)
                            else
                              SectionTitle(_steps[i]),
                            const SizedBox(height: 8),
                            ...switch (i) {
                              0 => _itemFields(),
                              1 => _priceFields(direct: direct),
                              _ => _placeFields(),
                            },
                            if (_editing) const SizedBox(height: 16),
                          ],
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          FormError(_error!),
                        ],
                        const SizedBox(height: 20),
                        _buildButtons(),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildPhotos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Photos (1 to ${AppConstants.maxListingPhotos}, the first is the cover)',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 96,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < _photos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _PhotoTile(
                    photo: _photos[i],
                    onRemove: () =>
                        setState(() => _photos = [..._photos]..removeAt(i)),
                  ),
                ),
              if (_photos.length < AppConstants.maxListingPhotos)
                Semantics(
                  button: true,
                  label: 'Add a photo',
                  child: InkWell(
                    onTap: _addPhoto,
                    child: Container(
                      width: 96,
                      decoration: BoxDecoration(
                        border: Border.all(color: BrandColors.inputBorder),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.add_a_photo_outlined),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _itemFields() => [
        _buildPhotos(),
        const SizedBox(height: 16),
        AppTextField(
          label: 'Title',
          controller: _title,
          textInputAction: TextInputAction.next,
          validator: _required,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.push('/listings/prohibited'),
            icon: const Icon(Icons.block),
            label: const Text('What you cannot list'),
          ),
        ),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _category,
          decoration: const InputDecoration(labelText: 'Category'),
          items: [
            for (final c in kItemCategories)
              DropdownMenuItem(value: c, child: Text(c)),
          ],
          validator: (v) => v == null ? 'Choose a category.' : null,
          onChanged: (v) => setState(() => _category = v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _condition,
          decoration: const InputDecoration(labelText: 'Condition'),
          items: [
            for (final c in _conditions)
              DropdownMenuItem(value: c, child: Text(c)),
          ],
          validator: (v) => v == null ? 'Choose the condition.' : null,
          onChanged: (v) => setState(() => _condition = v),
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'Description (optional)',
          controller: _description,
          maxLines: 4,
        ),
      ];

  List<Widget> _priceFields({required bool direct}) => [
        AppTextField(
          label: direct ? 'Asking price per day (NPR)' : 'Price per day (NPR)',
          controller: _price,
          keyboardType: TextInputType.number,
          helperText: direct
              ? 'You and the Renter agree on the final price yourselves.'
              : null,
          validator: _wholeNpr,
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'Declared value (NPR)',
          controller: _declared,
          keyboardType: TextInputType.number,
          helperText: direct
              ? 'What the item is worth. Not used while people arrange '
                  'directly; needed if Sapati arranges rentals again.'
              : 'What the item is worth. The refundable deposit is a '
                  'share of it, set by Sapati.',
          validator: _wholeNpr,
        ),
        // In Peer-to-Peer the two agree on how the item changes hands. A saved fee is kept.
        if (!direct) ...[
          const SizedBox(height: 12),
          AppTextField(
            label: 'Delivery fee (NPR)',
            controller: _deliveryFee,
            keyboardType: TextInputType.number,
            helperText: 'You bring the item to the Renter and collect it at '
                'the end. The Renter pays this on top; all of it is yours '
                '(0 for free delivery).',
            validator: (v) {
              if ((v ?? '').trim().isEmpty) return null;
              final n = parseNpr(v!);
              return n == null || n < 0 || n > Money.maxDeliveryFee
                  ? 'Enter 0 to 100,000 NPR.'
                  : null;
            },
          ),
        ],
      ];

  List<Widget> _placeFields() => [
        DropdownButtonFormField<Area>(
          isExpanded: true,
          initialValue: _area,
          decoration: const InputDecoration(labelText: 'Area'),
          items: [
            for (final a in Area.values)
              DropdownMenuItem(value: a, child: Text(a.label)),
          ],
          validator: (v) => v == null ? 'Choose the area.' : null,
          onChanged: (v) => setState(() => _area = v),
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'Landmark or neighbourhood',
          controller: _landmark,
          helperText: 'Shown to everyone, for example Jawalakhel Chowk.',
          validator: _required,
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'Rules (optional)',
          controller: _rules,
          maxLines: 3,
        ),
      ];

  Widget _buildButtons() {
    final active = _status == ItemStatus.active;
    if (!_lastStep) {
      return PrimaryButton(label: 'Continue', onPressed: _next);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrimaryButton(
          label: _editing
              ? (active ? 'Save changes' : 'Save and publish')
              : 'Publish',
          loading: _saving,
          onPressed: () => _save(publish: true),
        ),
        if (!_editing || !active) ...[
          const SizedBox(height: 8),
          SecondaryButton(
            label: 'Save as draft',
            onPressed: _saving ? null : () => _save(publish: false),
          ),
        ],
      ],
    );
  }
}

/// "Step 1 of 3" with a bar, and the name of the step.
class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          header: true,
          // Read out when the next part appears.
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Step ${step + 1} of ${_steps.length}',
                style: const TextStyle(color: BrandColors.textMuted),
              ),
              Text(_steps[step], style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: (step + 1) / _steps.length,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: BrandColors.pinkStrong,
                  backgroundColor: BrandColors.border,
                ),
              ),
            ],
          ),
        ),
      );
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.photo, required this.onRemove});

  final ListingPhoto photo;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final upload = photo.upload;
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 96,
            height: 96,
            child: upload != null
                ? Image.memory(upload.bytes, fit: BoxFit.cover)
                : Image.network(
                    photo.url!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const ColoredBox(
                      color: BrandColors.border,
                      child: Icon(Icons.image_outlined),
                    ),
                  ),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: IconButton(
            tooltip: 'Remove photo',
            style: IconButton.styleFrom(backgroundColor: Colors.black54),
            icon: const Icon(Icons.close, size: 16, color: Colors.white),
            onPressed: onRemove,
          ),
        ),
      ],
    );
  }
}
