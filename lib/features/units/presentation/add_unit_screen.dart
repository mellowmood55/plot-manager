import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/core/utils/unit_code.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class AddUnitScreen extends ConsumerStatefulWidget {
  const AddUnitScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<AddUnitScreen> createState() => _AddUnitScreenState();
}

class _AddUnitScreenState extends ConsumerState<AddUnitScreen> {
  final _code = TextEditingController();
  final _notes = TextEditingController();
  int _floor = 0;
  UnitType? _selectedType;
  UnitCondition _condition = UnitCondition.good;
  bool _loading = false;
  bool _codeTouched = false;
  bool _didInitSuggest = false;

  @override
  void dispose() {
    _code.dispose();
    _notes.dispose();
    super.dispose();
  }

  int? _firstFloorWithSpace(Property property, List<Unit> units) {
    final codes = units.map((u) => u.code).toList();
    for (var f = 0; f <= property.floorsCount; f++) {
      final cap = property.capacityForFloor(f);
      final used = UnitCode.usedOnFloor(codes, f);
      if (used < cap) return f;
    }
    return null;
  }

  void _ensureFloorHasSpace(Property property, List<Unit> units) {
    final cap = property.capacityForFloor(_floor);
    final used =
        UnitCode.usedOnFloor(units.map((u) => u.code).toList(), _floor);
    if (used < cap) return;
    final next = _firstFloorWithSpace(property, units);
    if (next != null && next != _floor) {
      _floor = next;
      _codeTouched = false;
      _code.clear();
    }
  }

  void _suggestCode(Property property, List<Unit> units) {
    final cap = property.capacityForFloor(_floor);
    final next = UnitCode.suggestNext(
      existingCodes: units.map((u) => u.code).toList(),
      floor: _floor,
      capacity: cap,
    );
    if (!_codeTouched) {
      _code.text = next ?? '';
    }
  }

  Future<void> _save(Property property, List<Unit> units) async {
    final cap = property.capacityForFloor(_floor);
    final used = UnitCode.usedOnFloor(units.map((u) => u.code).toList(), _floor);
    if (used >= cap) {
      showAppSnack(context, 'Floor $_floor is full (max $cap)', error: true);
      return;
    }
    if (_selectedType == null) {
      showAppSnack(context, 'Pick a unit type', error: true);
      return;
    }
    final normalized = UnitCode.normalize(_code.text, floor: _floor);
    setState(() => _code.text = normalized);

    setState(() => _loading = true);
    try {
      await ref.read(unitRepositoryProvider).createUnit(
            propertyId: widget.propertyId,
            unitTypeId: _selectedType!.id,
            code: normalized,
            floor: _floor,
            condition: _condition,
            conditionNotes: _notes.text,
          );
      ref.invalidate(unitsProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(context, 'Unit $normalized added');
        context.pop();
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final types = ref.watch(unitTypesProvider(widget.propertyId));
    final property = ref.watch(propertyProvider(widget.propertyId));
    final units = ref.watch(unitsProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Add unit')),
        body: property.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (p) {
            return types.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('$e')),
              data: (list) {
                final unitList = units.asData?.value ?? [];
                if (!_didInitSuggest && !_codeTouched && units.hasValue) {
                  _didInitSuggest = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    setState(() {
                      _ensureFloorHasSpace(p, unitList);
                      _suggestCode(p, unitList);
                    });
                  });
                }

                final cap = p.capacityForFloor(_floor);
                final used =
                    UnitCode.usedOnFloor(unitList.map((u) => u.code).toList(), _floor);
                final remaining = (cap - used).clamp(0, cap);

                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    GlowCard(
                      child: Text(
                        'Floor $_floor · ${UnitCode.letterForFloor(_floor)}-### · '
                        '$used / $cap used · $remaining left',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DropdownButtonFormField<int>(
                      // ignore: deprecated_member_use
                      value: _floor,
                      decoration: const InputDecoration(labelText: 'Floor'),
                      items: [
                        for (var f = 0; f <= p.floorsCount; f++)
                          DropdownMenuItem(
                            value: f,
                            child: Text(
                              'Floor $f (${UnitCode.letterForFloor(f)})'
                              '${p.capacityForFloor(f) > 0 ? ' · max ${p.capacityForFloor(f)}' : ''}',
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _floor = v;
                          _codeTouched = false;
                          _code.clear();
                          _ensureFloorHasSpace(p, unitList);
                          _suggestCode(p, unitList);
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _code,
                      decoration: const InputDecoration(
                        labelText: 'Unit code',
                        hintText: 'A1, a-1, A001 → auto A-001',
                      ),
                      onChanged: (_) => _codeTouched = true,
                      onEditingComplete: () {
                        setState(() {
                          _code.text =
                              UnitCode.normalize(_code.text, floor: _floor);
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: remaining == 0
                          ? null
                          : () {
                              setState(() {
                                _codeTouched = false;
                                _code.clear();
                                _suggestCode(p, unitList);
                              });
                            },
                      child: const Text('Suggest next code'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<UnitType>(
                      // ignore: deprecated_member_use
                      value: _selectedType,
                      decoration: const InputDecoration(labelText: 'Unit type'),
                      items: list
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text('${t.name} · ${formatKes(t.rentKes)}'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _selectedType = v),
                    ),
                    if (_selectedType != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Rent (fixed): ${formatKes(_selectedType!.rentKes)}',
                        style: TextStyle(
                          color: AppColors.accentGreen,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    DropdownButtonFormField<UnitCondition>(
                      // ignore: deprecated_member_use
                      value: _condition,
                      decoration: const InputDecoration(labelText: 'Condition'),
                      items: UnitCondition.values
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Text(
                                unitConditionToDb(c).replaceAll('_', ' '),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _condition = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _notes,
                      maxLines: 3,
                      decoration:
                          const InputDecoration(labelText: 'Condition notes'),
                    ),
                    const SizedBox(height: 28),
                    ElevatedButton(
                      onPressed: _loading || remaining == 0
                          ? null
                          : () => _save(p, unitList),
                      child: _loading
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              remaining == 0
                                  ? 'Floor full'
                                  : 'Save vacant unit',
                            ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
