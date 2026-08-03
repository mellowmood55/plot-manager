import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/features/tenants/data/tenant_onboarding_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class CreateTicketScreen extends ConsumerStatefulWidget {
  const CreateTicketScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<CreateTicketScreen> createState() => _CreateTicketScreenState();
}

class _CreateTicketScreenState extends ConsumerState<CreateTicketScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _access = TextEditingController();
  final _urgency = TextEditingController();
  Unit? _unit;
  TicketScope _scope = TicketScope.unit;
  String _category = 'plumbing';
  TicketSeverity _severity = TicketSeverity.medium;
  bool _blocks = false;
  bool _loading = false;
  final List<Uint8List> _photos = [];

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _access.dispose();
    _urgency.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 70,
      maxWidth: 1600,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _photos.add(bytes));
  }

  Future<void> _pickGallery() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
      maxWidth: 1600,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _photos.add(bytes));
  }

  Future<void> _submit() async {
    final isUnitScope = _scope == TicketScope.unit;
    if (_title.text.trim().isEmpty || (isUnitScope && _unit == null)) {
      showAppSnack(
        context,
        isUnitScope ? 'Unit and title are required' : 'Title is required',
        error: true,
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final ticket = await ref.read(maintenanceRepositoryProvider).createTicket(
            propertyId: widget.propertyId,
            scope: _scope,
            unitId: isUnitScope ? _unit!.id : null,
            category: _category,
            title: _title.text,
            description: _description.text,
            severity: _severity,
            blocksOccupancy: _blocks,
            accessNotes: _access.text,
            urgencyNote: _urgency.text,
          );
      final photoFolder = isUnitScope ? _unit!.id : 'common';
      for (final bytes in _photos) {
        await ref.read(maintenanceRepositoryProvider).uploadTicketPhoto(
              propertyId: widget.propertyId,
              unitId: photoFolder,
              ticketId: ticket.id,
              bytes: bytes,
              ext: 'jpg',
            );
      }
      await NotificationRepository(ref.read(supabaseClientProvider)).create(
        type: 'ticket_created',
        title: 'Maintenance: ${_title.text.trim()}',
        body: '${isUnitScope ? _unit!.code : 'Common area'} · $_category',
        propertyId: widget.propertyId,
      );
      ref.invalidate(ticketsProvider(widget.propertyId));
      ref.invalidate(unitsProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(context, 'Ticket created');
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
    final units = ref.watch(unitsProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('New ticket')),
        body: units.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (list) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                SegmentedButton<TicketScope>(
                  segments: const [
                    ButtonSegment(
                      value: TicketScope.unit,
                      label: Text('Unit issue'),
                      icon: Icon(Icons.meeting_room_outlined),
                    ),
                    ButtonSegment(
                      value: TicketScope.common,
                      label: Text('Common area'),
                      icon: Icon(Icons.apartment_outlined),
                    ),
                  ],
                  selected: {_scope},
                  onSelectionChanged: (s) =>
                      setState(() => _scope = s.first),
                ),
                const SizedBox(height: 12),
                if (_scope == TicketScope.unit) ...[
                  DropdownButtonFormField<Unit>(
                    // ignore: deprecated_member_use
                    value: _unit,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: list
                        .map(
                          (u) => DropdownMenuItem(
                            value: u,
                            child: Text(u.code),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _unit = v),
                  ),
                  const SizedBox(height: 12),
                ] else ...[
                  Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Common-area tickets are not tied to a unit (e.g. corridor lights, gate, water tank).',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                ],
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: _category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    'window',
                    'plumbing',
                    'electrical',
                    'door',
                    'paint',
                    'ceiling',
                    'other',
                  ]
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _category = v ?? _category),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<TicketSeverity>(
                  // ignore: deprecated_member_use
                  value: _severity,
                  decoration: const InputDecoration(labelText: 'Severity'),
                  items: TicketSeverity.values
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(s.name),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _severity = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _description,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _urgency,
                  decoration: const InputDecoration(
                    labelText: 'Urgency note (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _access,
                  decoration: const InputDecoration(
                    labelText: 'Preferred access / visit time',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Blocks re-letting'),
                  value: _blocks,
                  onChanged: (v) => setState(() => _blocks = v),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Photos',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickPhoto,
                      icon: const Icon(Icons.photo_camera),
                      label: const Text('Camera'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickGallery,
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Gallery'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_photos.isNotEmpty)
                  SizedBox(
                    height: 88,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _photos.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        return GlowCard(
                          margin: EdgeInsets.zero,
                          padding: EdgeInsets.zero,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(
                              _photos[i],
                              width: 88,
                              height: 88,
                              fit: BoxFit.cover,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Create ticket'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _loading ? null : () => context.pop(),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
