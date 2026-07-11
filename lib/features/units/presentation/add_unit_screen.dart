import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';

class AddUnitScreen extends ConsumerStatefulWidget {
  const AddUnitScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<AddUnitScreen> createState() => _AddUnitScreenState();
}

class _AddUnitScreenState extends ConsumerState<AddUnitScreen> {
  final _code = TextEditingController();
  final _floor = TextEditingController(text: '0');
  final _notes = TextEditingController();
  UnitType? _selectedType;
  UnitCondition _condition = UnitCondition.good;
  bool _loading = false;

  @override
  void dispose() {
    _code.dispose();
    _floor.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_code.text.trim().isEmpty || _selectedType == null) {
      showAppSnack(context, 'Code and unit type are required', error: true);
      return;
    }
    final floor = int.tryParse(_floor.text);
    if (floor == null || floor < 0) {
      showAppSnack(context, 'Enter a valid floor', error: true);
      return;
    }

    setState(() => _loading = true);
    try {
      await ref.read(unitRepositoryProvider).createUnit(
            propertyId: widget.propertyId,
            unitTypeId: _selectedType!.id,
            code: _code.text,
            floor: floor,
            condition: _condition,
            conditionNotes: _notes.text,
          );
      ref.invalidate(unitsProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(context, 'Unit added as vacant');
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

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Add unit')),
        body: types.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (list) {
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                property.when(
                  data: (p) => Text(
                    'Max floor: ${p.floorsCount}',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _code,
                  decoration: const InputDecoration(
                    labelText: 'Unit code',
                    hintText: 'e.g. A-204',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _floor,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Floor'),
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
                    style: const TextStyle(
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
                          child: Text(unitConditionToDb(c).replaceAll('_', ' ')),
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
                  decoration: const InputDecoration(labelText: 'Condition notes'),
                ),
                const SizedBox(height: 28),
                ElevatedButton(
                  onPressed: _loading ? null : _save,
                  child: _loading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save vacant unit'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
