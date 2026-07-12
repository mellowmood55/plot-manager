import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/core/utils/unit_code.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class AddPropertyWizard extends ConsumerStatefulWidget {
  const AddPropertyWizard({super.key});

  @override
  ConsumerState<AddPropertyWizard> createState() => _AddPropertyWizardState();
}

class _AddPropertyWizardState extends ConsumerState<AddPropertyWizard> {
  final _pageController = PageController();
  int _step = 0;
  bool _loading = false;

  final _name = TextEditingController();
  final _address = TextEditingController();
  final _county = TextEditingController();
  final _town = TextEditingController();
  final _floors = TextEditingController(text: '4');
  final _paybill = TextEditingController();
  final _till = TextEditingController();
  final _defaultPerFloor = TextEditingController(text: '4');

  /// floor index → capacity
  final Map<int, TextEditingController> _floorCaps = {};

  final List<UnitTypeDraft> _types = [
    UnitTypeDraft(name: 'Bedsitter', rentKes: 12000),
    UnitTypeDraft(name: '1 Bedroom', rentKes: 18000),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    _name.dispose();
    _address.dispose();
    _county.dispose();
    _town.dispose();
    _floors.dispose();
    _paybill.dispose();
    _till.dispose();
    _defaultPerFloor.dispose();
    for (final c in _floorCaps.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncFloorCaps() {
    final floors = int.tryParse(_floors.text) ?? 0;
    final def = int.tryParse(_defaultPerFloor.text) ?? 4;
    for (var f = 0; f <= floors; f++) {
      _floorCaps.putIfAbsent(f, () => TextEditingController(text: '$def'));
    }
    final toRemove =
        _floorCaps.keys.where((k) => k > floors).toList(growable: false);
    for (final k in toRemove) {
      _floorCaps.remove(k)?.dispose();
    }
  }

  Map<String, int> _buildUnitsPerFloor() {
    _syncFloorCaps();
    return {
      for (final e in _floorCaps.entries)
        '${e.key}': int.tryParse(e.value.text) ?? 4,
    };
  }

  void _next() {
    if (_step == 0) {
      if (_name.text.trim().isEmpty) {
        showAppSnack(context, 'Property name is required', error: true);
        return;
      }
      final floors = int.tryParse(_floors.text);
      if (floors == null || floors < 0) {
        showAppSnack(context, 'Enter a valid floors count', error: true);
        return;
      }
      _syncFloorCaps();
    }
    if (_step == 1) {
      final caps = _buildUnitsPerFloor();
      if (caps.values.any((v) => v < 1)) {
        showAppSnack(context, 'Each floor needs at least 1 unit slot', error: true);
        return;
      }
    }
    if (_step == 2) {
      if (_types.isEmpty ||
          _types.any((t) => t.name.trim().isEmpty || t.rentKes <= 0)) {
        showAppSnack(
          context,
          'Add at least one unit type with a fixed rent (KES)',
          error: true,
        );
        return;
      }
    }
    if (_step < 3) {
      setState(() => _step++);
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _back() {
    if (_step == 0) {
      context.pop();
      return;
    }
    setState(() => _step--);
    _pageController.previousPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    try {
      final property =
          await ref.read(propertyRepositoryProvider).createPropertyWithUnitTypes(
                name: _name.text,
                floorsCount: int.parse(_floors.text),
                address: _address.text,
                county: _county.text,
                town: _town.text,
                paybill: _paybill.text,
                tillNumber: _till.text,
                unitTypes: _types,
                unitsPerFloor: _buildUnitsPerFloor(),
                unitCodeFormat: UnitCode.defaultFormat,
              );
      ref.invalidate(propertiesProvider);
      if (mounted) {
        showAppSnack(context, 'Property registered');
        context.go('/properties/${property.id}');
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _back,
          ),
          title: Text('New property · ${_step + 1}/4'),
        ),
        body: Column(
          children: [
            LinearProgressIndicator(
              value: (_step + 1) / 4,
              backgroundColor: AppColors.surface,
              color: AppColors.accentGreen,
              minHeight: 3,
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _DetailsStep(
                    name: _name,
                    address: _address,
                    county: _county,
                    town: _town,
                    floors: _floors,
                    paybill: _paybill,
                    till: _till,
                  ),
                  _CapacityStep(
                    floorsController: _floors,
                    defaultPerFloor: _defaultPerFloor,
                    floorCaps: _floorCaps,
                    onApplyDefault: () {
                      final def = _defaultPerFloor.text;
                      for (final c in _floorCaps.values) {
                        c.text = def;
                      }
                      setState(() {});
                    },
                    onRebuild: () {
                      _syncFloorCaps();
                      setState(() {});
                    },
                  ),
                  _UnitTypesStep(
                    types: _types,
                    onChanged: () => setState(() {}),
                  ),
                  _ConfirmStep(
                    name: _name.text,
                    floors: _floors.text,
                    town: _town.text,
                    types: _types,
                    unitsPerFloor: _buildUnitsPerFloor(),
                  ),
                ],
              ),
            ),
            PrimaryCtaBar(
              label: _step == 3 ? 'Register property' : 'Continue',
              loading: _loading,
              onPressed: _step == 3 ? _submit : _next,
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailsStep extends StatelessWidget {
  const _DetailsStep({
    required this.name,
    required this.address,
    required this.county,
    required this.town,
    required this.floors,
    required this.paybill,
    required this.till,
  });

  final TextEditingController name;
  final TextEditingController address;
  final TextEditingController county;
  final TextEditingController town;
  final TextEditingController floors;
  final TextEditingController paybill;
  final TextEditingController till;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SectionHeader(
          title: 'Building details',
          subtitle: 'Name and floors unlock unit registration',
        ),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Property name')),
        const SizedBox(height: 12),
        TextField(controller: address, decoration: const InputDecoration(labelText: 'Address')),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: town,
                decoration: const InputDecoration(labelText: 'Town'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: county,
                decoration: const InputDecoration(labelText: 'County'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: floors,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Top floor index (0 = ground only)',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: paybill,
          decoration: const InputDecoration(labelText: 'M-Pesa Paybill (optional)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: till,
          decoration: const InputDecoration(labelText: 'Till number (optional)'),
        ),
      ],
    );
  }
}

class _CapacityStep extends StatelessWidget {
  const _CapacityStep({
    required this.floorsController,
    required this.defaultPerFloor,
    required this.floorCaps,
    required this.onApplyDefault,
    required this.onRebuild,
  });

  final TextEditingController floorsController;
  final TextEditingController defaultPerFloor;
  final Map<int, TextEditingController> floorCaps;
  final VoidCallback onApplyDefault;
  final VoidCallback onRebuild;

  @override
  Widget build(BuildContext context) {
    final floors = int.tryParse(floorsController.text) ?? 0;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SectionHeader(
          title: 'Units per floor & ID format',
          subtitle: 'Floor 0 → A-001, Floor 1 → B-001 · capacity blocks overfill',
        ),
        GlowCard(
          glowColor: AppColors.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Format: LETTER-###',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Examples: ${UnitCode.format('A', 1)}, ${UnitCode.format('B', 1)}, ${UnitCode.format(UnitCode.letterForFloor(floors), 1)}',
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: defaultPerFloor,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Default units / floor'),
                onChanged: (_) => onRebuild(),
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton(
              onPressed: onApplyDefault,
              child: const Text('Apply all'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...List.generate(floors + 1, (f) {
          final c = floorCaps[f];
          if (c == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onRebuild());
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlowCard(
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Floor $f · letter ${UnitCode.letterForFloor(f)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  SizedBox(
                    width: 88,
                    child: TextField(
                      controller: c,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: 'Max'),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _UnitTypesStep extends StatelessWidget {
  const _UnitTypesStep({required this.types, required this.onChanged});

  final List<UnitTypeDraft> types;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SectionHeader(
          title: 'Unit types & fixed rents',
          subtitle: 'Every unit of a type inherits this KES rent',
        ),
        ...List.generate(types.length, (i) {
          final t = types[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: GlowCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: t.name,
                          decoration: const InputDecoration(labelText: 'Type name'),
                          onChanged: (v) {
                            t.name = v;
                            onChanged();
                          },
                        ),
                      ),
                      IconButton(
                        onPressed: types.length == 1
                            ? null
                            : () {
                                types.removeAt(i);
                                onChanged();
                              },
                        icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    initialValue: t.rentKes.toStringAsFixed(0),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Fixed rent (KES)'),
                    onChanged: (v) {
                      t.rentKes = double.tryParse(v) ?? 0;
                      onChanged();
                    },
                  ),
                ],
              ),
            ),
          );
        }),
        OutlinedButton.icon(
          onPressed: () {
            types.add(UnitTypeDraft(name: '', rentKes: 0));
            onChanged();
          },
          icon: const Icon(Icons.add),
          label: const Text('Add unit type'),
        ),
      ],
    );
  }
}

class _ConfirmStep extends StatelessWidget {
  const _ConfirmStep({
    required this.name,
    required this.floors,
    required this.town,
    required this.types,
    required this.unitsPerFloor,
  });

  final String name;
  final String floors;
  final String town;
  final List<UnitTypeDraft> types;
  final Map<String, int> unitsPerFloor;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SectionHeader(
          title: 'Confirm',
          subtitle: 'Unit types lock rent; floors lock capacity & codes',
        ),
        Text(
          name.isEmpty ? 'Untitled' : name,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          '${town.isEmpty ? 'Kenya' : town} · top floor $floors',
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 16),
        ...unitsPerFloor.entries.map(
          (e) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'Floor ${e.key} (${UnitCode.letterForFloor(int.parse(e.key))}): ${e.value} units',
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...types.map(
          (t) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  formatKes(t.rentKes),
                  style: const TextStyle(color: AppColors.accentGreen),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
