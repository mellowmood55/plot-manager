import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';

class MoveOutInspectionScreen extends ConsumerStatefulWidget {
  const MoveOutInspectionScreen({
    super.key,
    required this.propertyId,
    required this.unitId,
  });

  final String propertyId;
  final String unitId;

  @override
  ConsumerState<MoveOutInspectionScreen> createState() =>
      _MoveOutInspectionScreenState();
}

class _MoveOutInspectionScreenState
    extends ConsumerState<MoveOutInspectionScreen> {
  UnitCondition _condition = UnitCondition.good;
  final _notes = TextEditingController();
  final List<_DamageDraft> _damages = [];
  bool _loading = false;
  String? _tenancyId;

  @override
  void initState() {
    super.initState();
    _loadTenancy();
  }

  Future<void> _loadTenancy() async {
    final tenancy = await ref
        .read(tenantRepositoryProvider)
        .activeTenancyForUnit(widget.unitId);
    if (mounted) setState(() => _tenancyId = tenancy?.id);
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    try {
      await ref.read(inspectionRepositoryProvider).createMoveOutInspection(
            unitId: widget.unitId,
            propertyId: widget.propertyId,
            tenancyId: _tenancyId,
            condition: _condition,
            notes: _notes.text,
            damages: _damages
                .map(
                  (d) => DamageLine(
                    category: d.category,
                    title: d.title,
                    description: d.description,
                    severity: d.severity,
                    blocksOccupancy: d.blocksOccupancy,
                  ),
                )
                .toList(),
          );
      ref.invalidate(unitsProvider(widget.propertyId));
      ref.invalidate(ticketsProvider(widget.propertyId));
      ref.invalidate(activeTenanciesProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(context, 'Move-out complete. Damages logged as tickets.');
        context.go('/properties/${widget.propertyId}/units');
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _addDamage() {
    setState(() {
      _damages.add(
        _DamageDraft(
          category: 'window',
          title: 'Broken window',
          severity: TicketSeverity.medium,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Move-out inspection')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            const SectionHeader(
              title: 'Unit check',
              subtitle: 'Condition update + damages become maintenance tickets',
            ),
            DropdownButtonFormField<UnitCondition>(
              // ignore: deprecated_member_use
              value: _condition,
              decoration: const InputDecoration(labelText: 'Condition after check'),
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
              decoration: const InputDecoration(labelText: 'Inspection notes'),
            ),
            const SizedBox(height: 20),
            SectionHeader(
              title: 'Damages',
              action: TextButton.icon(
                onPressed: _addDamage,
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
            ),
            if (_damages.isEmpty)
              const Text(
                'No damages. Unit can return to vacant after vacate.',
                style: TextStyle(color: AppColors.muted),
              ),
            ...List.generate(_damages.length, (i) {
              final d = _damages[i];
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            // ignore: deprecated_member_use
                            value: d.category,
                            decoration:
                                const InputDecoration(labelText: 'Category'),
                            items: const [
                              'window',
                              'plumbing',
                              'electrical',
                              'door',
                              'paint',
                              'ceiling',
                              'other',
                            ]
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => d.category = v);
                            },
                          ),
                        ),
                        IconButton(
                          onPressed: () => setState(() => _damages.removeAt(i)),
                          icon: const Icon(Icons.delete_outline,
                              color: AppColors.danger),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      initialValue: d.title,
                      decoration: const InputDecoration(labelText: 'Title'),
                      onChanged: (v) => d.title = v,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      initialValue: d.description,
                      decoration: const InputDecoration(labelText: 'Details'),
                      onChanged: (v) => d.description = v,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Blocks re-letting'),
                      subtitle: const Text('Sets unit under maintenance'),
                      value: d.blocksOccupancy,
                      activeThumbColor: AppColors.danger,
                      onChanged: (v) => setState(() => d.blocksOccupancy = v),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
        bottomNavigationBar: PrimaryCtaBar(
          label: 'Complete move-out',
          loading: _loading,
          onPressed: _submit,
        ),
      ),
    );
  }
}

class _DamageDraft {
  _DamageDraft({
    required this.category,
    required this.title,
    this.severity = TicketSeverity.medium,
  });

  String category;
  String title;
  String? description;
  TicketSeverity severity;
  bool blocksOccupancy = false;
}
