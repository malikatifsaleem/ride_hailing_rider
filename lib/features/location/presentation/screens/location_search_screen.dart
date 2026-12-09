import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/layout.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../ride/presentation/controllers/booking_controllers.dart';
import '../../domain/entities/place.dart';
import '../controllers/place_search_controller.dart';

class LocationSearchScreen extends ConsumerStatefulWidget {
  const LocationSearchScreen({required this.initialField, super.key});

  final LocationField initialField;

  @override
  ConsumerState<LocationSearchScreen> createState() => _LocationSearchScreenState();
}

class _LocationSearchScreenState extends ConsumerState<LocationSearchScreen> {
  late LocationField _field = widget.initialField;
  final _pickupController = TextEditingController();
  final _destinationController = TextEditingController();
  final _pickupFocus = FocusNode();
  final _destinationFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final draft = ref.read(bookingDraftProvider);
    _pickupController.text = draft.pickup?.name ?? '';
    _destinationController.text = draft.destination?.name ?? '';
    _pickupFocus.addListener(() => _onFocus(LocationField.pickup, _pickupFocus));
    _destinationFocus.addListener(() => _onFocus(LocationField.destination, _destinationFocus));
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusFor(_field).requestFocus());
  }

  @override
  void dispose() {
    _pickupController.dispose();
    _destinationController.dispose();
    _pickupFocus.dispose();
    _destinationFocus.dispose();
    super.dispose();
  }

  FocusNode _focusFor(LocationField field) =>
      field == LocationField.pickup ? _pickupFocus : _destinationFocus;

  TextEditingController _controllerFor(LocationField field) =>
      field == LocationField.pickup ? _pickupController : _destinationController;

  void _onFocus(LocationField field, FocusNode node) {
    if (!node.hasFocus || _field == field) return;
    setState(() => _field = field);
    final controller = _controllerFor(field);
    controller.selection = TextSelection(baseOffset: 0, extentOffset: controller.text.length);
    ref.read(placeSearchControllerProvider.notifier).updateQuery('');
  }

  void _select(Place place) {
    final draft = ref.read(bookingDraftProvider.notifier);
    if (_field == LocationField.pickup) {
      draft.setPickup(place);
      _pickupController.text = place.name;
      if (ref.read(bookingDraftProvider).destination == null) {
        _destinationFocus.requestFocus();
        return;
      }
    } else {
      draft.setDestination(place);
      _destinationController.text = place.name;
      if (ref.read(bookingDraftProvider).pickup == null) {
        _pickupFocus.requestFocus();
        return;
      }
    }
    FocusScope.of(context).unfocus();
    context.go(AppRoutes.options);
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(placeSearchControllerProvider);
    final currentPlace = ref.watch(currentPlaceProvider).value;
    final query = ref.read(placeSearchControllerProvider.notifier).query;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Plan your ride')),
      body: ResponsiveCenter(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
              child: Column(
                children: [
                  _SearchField(
                    key: const ValueKey('pickup-field'),
                    controller: _pickupController,
                    focusNode: _pickupFocus,
                    hint: 'Pickup location',
                    dotColor: AppColors.primary,
                    onChanged: ref.read(placeSearchControllerProvider.notifier).updateQuery,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _SearchField(
                    key: const ValueKey('destination-field'),
                    controller: _destinationController,
                    focusNode: _destinationFocus,
                    hint: 'Where to?',
                    dotColor: AppColors.ink,
                    onChanged: ref.read(placeSearchControllerProvider.notifier).updateQuery,
                  ),
                ],
              ),
            ),
            if (results.isLoading) const LinearProgressIndicator(minHeight: 2) else const Divider(),
            Expanded(
              child: switch (results) {
                AsyncValue(:final error?) => ErrorView(
                    title: "Couldn't search places",
                    message: error is Failure ? error.message : 'Please try again.',
                    onRetry: ref.read(placeSearchControllerProvider.notifier).retry,
                  ),
                AsyncValue(:final value?) => _ResultsList(
                    places: value,
                    query: query,
                    currentPlace: _field == LocationField.pickup ? currentPlace : null,
                    onSelect: _select,
                  ),
                _ => const SizedBox.shrink(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.dotColor,
    required this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final Color dotColor;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(Icons.circle, size: 12, color: dotColor),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
      ),
    );
  }
}

class _ResultsList extends StatelessWidget {
  const _ResultsList({
    required this.places,
    required this.query,
    required this.currentPlace,
    required this.onSelect,
  });

  final List<Place> places;
  final String query;
  final Place? currentPlace;
  final ValueChanged<Place> onSelect;

  @override
  Widget build(BuildContext context) {
    if (places.isEmpty && currentPlace == null) {
      return EmptyView(
        icon: Icons.search_off_rounded,
        title: 'No places found',
        message: query.isEmpty
            ? 'Start typing to search for a place.'
            : 'We couldn\'t find anything matching "$query". Try a landmark or area name.',
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      children: [
        if (currentPlace != null)
          ListTile(
            key: const ValueKey('use-current-location'),
            leading: const CircleAvatar(
              backgroundColor: AppColors.infoSoft,
              child: Icon(Icons.my_location_rounded, color: AppColors.info),
            ),
            title: const Text('Use current location'),
            subtitle: Text(currentPlace!.address, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => onSelect(currentPlace!),
          ),
        if (query.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xs),
            child: Text('Popular places', style: Theme.of(context).textTheme.labelLarge),
          ),
        for (final place in places)
          ListTile(
            key: ValueKey('place-${place.id}'),
            leading: const CircleAvatar(
              backgroundColor: AppColors.background,
              child: Icon(Icons.place_outlined, color: AppColors.ink),
            ),
            title: Text(place.name),
            subtitle: Text(place.address, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => onSelect(place),
          ),
      ],
    );
  }
}
