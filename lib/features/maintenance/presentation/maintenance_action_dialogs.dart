import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/maintenance/data/contractor_repository.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';

const _skillOptions = [
  'plumbing',
  'electrical',
  'carpentry',
  'painting',
  'cleaning',
  'security',
  'other',
];

Future<bool> showAssignContractorDialog({
  required BuildContext context,
  required WidgetRef ref,
  required MaintenanceTicket ticket,
  bool reassign = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _AssignContractorDialog(
      ticket: ticket,
      reassign: reassign,
    ),
  );
  return result == true;
}

Future<bool> showStartWorkDialog({
  required BuildContext context,
  required WidgetRef ref,
  required String ticketId,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _StartWorkDialog(ticketId: ticketId),
  );
  return result == true;
}

Future<bool> showCompleteWorkDialog({
  required BuildContext context,
  required WidgetRef ref,
  required MaintenanceTicket ticket,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _CompleteWorkDialog(ticket: ticket),
  );
  return result == true;
}

Future<bool> showVerifyTicketDialog({
  required BuildContext context,
  required WidgetRef ref,
  required String ticketId,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _VerifyTicketDialog(ticketId: ticketId),
  );
  return result == true;
}

Future<bool> showRejectWorkDialog({
  required BuildContext context,
  required WidgetRef ref,
  required String ticketId,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _RejectWorkDialog(ticketId: ticketId),
  );
  return result == true;
}

Future<bool> showCancelTicketDialog({
  required BuildContext context,
  required WidgetRef ref,
  required String ticketId,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Cancel ticket?'),
      content: const Text(
        'This closes the ticket without assigning a contractor. This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Keep open'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Cancel ticket'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  try {
    await ref.read(maintenanceRepositoryProvider).cancelTicket(ticketId: ticketId);
    return true;
  } catch (e) {
    if (context.mounted) showAppSnack(context, e.toString(), error: true);
    return false;
  }
}

// ---------------------------------------------------------------------------
// Assign / Reassign
// ---------------------------------------------------------------------------
class _AssignContractorDialog extends ConsumerStatefulWidget {
  const _AssignContractorDialog({
    required this.ticket,
    required this.reassign,
  });

  final MaintenanceTicket ticket;
  final bool reassign;

  @override
  ConsumerState<_AssignContractorDialog> createState() =>
      _AssignContractorDialogState();
}

class _AssignContractorDialogState
    extends ConsumerState<_AssignContractorDialog> {
  List<Contractor> _matched = [];
  List<Contractor> _browse = [];
  Contractor? _selected;
  bool _loading = true;
  bool _saving = false;
  bool _showBrowse = false;
  bool _addingNew = false;
  DateTime? _scheduled;
  final _estimate = TextEditingController();
  final _newName = TextEditingController();
  final _newPhone = TextEditingController();
  final Set<String> _newSkills = {};

  @override
  void initState() {
    super.initState();
    _newSkills.add(widget.ticket.category.toLowerCase());
    _scheduled = DateTime.now().add(const Duration(days: 1));
    _load();
  }

  @override
  void dispose() {
    _estimate.dispose();
    _newName.dispose();
    _newPhone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final repo = ref.read(contractorRepositoryProvider);
      final matched = await repo.listForProperty(
        widget.ticket.propertyId,
        skill: widget.ticket.category,
      );
      final allProperty = await repo.listForProperty(widget.ticket.propertyId);
      final browse = await repo.listBrowseOtherProperties(
        widget.ticket.propertyId,
        skill: widget.ticket.category,
      );
      if (!mounted) return;
      setState(() {
        _matched = matched.isNotEmpty ? matched : allProperty;
        _browse = browse;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showAppSnack(context, e.toString(), error: true);
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _scheduled ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
    );
    if (d == null) return;
    if (!mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduled ?? now),
    );
    setState(() {
      _scheduled = DateTime(
        d.year,
        d.month,
        d.day,
        t?.hour ?? 9,
        t?.minute ?? 0,
      );
    });
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      final repo = ref.read(contractorRepositoryProvider);
      late final String contractorId;
      if (_addingNew) {
        if (_newName.text.trim().isEmpty || _newPhone.text.trim().isEmpty) {
          showAppSnack(context, 'Name and phone are required', error: true);
          return;
        }
        final created = await repo.createAndLink(
          propertyId: widget.ticket.propertyId,
          name: _newName.text,
          phone: _newPhone.text,
          skills: _newSkills.isEmpty
              ? [widget.ticket.category]
              : _newSkills.toList(),
        );
        contractorId = created.id;
      } else {
        if (_selected == null) {
          showAppSnack(context, 'Select a contractor', error: true);
          return;
        }
        await repo.linkToProperty(widget.ticket.propertyId, _selected!.id);
        contractorId = _selected!.id;
      }

      await ref.read(maintenanceRepositoryProvider).assignContractor(
            ticketId: widget.ticket.id,
            contractorId: contractorId,
            scheduledAt: _scheduled,
            estimatedCostKes: double.tryParse(_estimate.text),
            reassign: widget.reassign,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(widget.reassign ? 'Reassign contractor' : 'Assign contractor'),
      content: SizedBox(
        width: 420,
        child: _loading
            ? const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              )
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Skill filter: ${widget.ticket.category}',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Directory')),
                        ButtonSegment(value: true, label: Text('Add new')),
                      ],
                      selected: {_addingNew},
                      onSelectionChanged: (s) =>
                          setState(() => _addingNew = s.first),
                    ),
                    const SizedBox(height: 12),
                    if (_addingNew) ...[
                      TextField(
                        controller: _newName,
                        decoration: const InputDecoration(labelText: 'Name'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _newPhone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'Phone'),
                      ),
                      const SizedBox(height: 8),
                      Text('Skills',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      Wrap(
                        spacing: 6,
                        children: _skillOptions.map((s) {
                          final selected = _newSkills.contains(s);
                          return FilterChip(
                            label: Text(s),
                            selected: selected,
                            onSelected: (v) => setState(() {
                              if (v) {
                                _newSkills.add(s);
                              } else {
                                _newSkills.remove(s);
                              }
                            }),
                          );
                        }).toList(),
                      ),
                    ] else ...[
                      if (_matched.isEmpty)
                        Text(
                          'No contractors for this property yet. Add new or browse others.',
                          style: TextStyle(color: AppColors.muted),
                        )
                      else
                        ..._matched.map(
                          (c) => RadioListTile<Contractor>(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: c,
                            // ignore: deprecated_member_use
                            groupValue: _selected,
                            // ignore: deprecated_member_use
                            onChanged: (v) => setState(() => _selected = v),
                            title: Text(c.name),
                            subtitle: Text(
                              '${c.phone} · ${c.skills.join(', ')}',
                              style: TextStyle(
                                  color: AppColors.muted, fontSize: 12),
                            ),
                          ),
                        ),
                      TextButton(
                        onPressed: () =>
                            setState(() => _showBrowse = !_showBrowse),
                        child: Text(
                          _showBrowse
                              ? 'Hide other properties'
                              : 'Browse contractors from other properties',
                        ),
                      ),
                      if (_showBrowse)
                        ..._browse.map(
                          (c) => RadioListTile<Contractor>(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: c,
                            // ignore: deprecated_member_use
                            groupValue: _selected,
                            // ignore: deprecated_member_use
                            onChanged: (v) => setState(() => _selected = v),
                            title: Text(c.name),
                            subtitle: Text(
                              '${c.phone} · ${c.skills.join(', ')}',
                              style: TextStyle(
                                  color: AppColors.muted, fontSize: 12),
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Scheduled date'),
                      subtitle: Text(
                        _scheduled == null
                            ? 'Pick a date'
                            : _scheduled!.toLocal().toString().substring(0, 16),
                      ),
                      trailing: const Icon(Icons.event),
                      onTap: _pickDate,
                    ),
                    TextField(
                      controller: _estimate,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Estimated cost (KES, optional)',
                      ),
                    ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.reassign ? 'Reassign' : 'Assign'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Start work
// ---------------------------------------------------------------------------
class _StartWorkDialog extends ConsumerStatefulWidget {
  const _StartWorkDialog({required this.ticketId});

  final String ticketId;

  @override
  ConsumerState<_StartWorkDialog> createState() => _StartWorkDialogState();
}

class _StartWorkDialogState extends ConsumerState<_StartWorkDialog> {
  DateTime _started = DateTime.now();
  final _notes = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _started,
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d == null) return;
    if (!mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_started),
    );
    setState(() {
      _started = DateTime(
        d.year,
        d.month,
        d.day,
        t?.hour ?? _started.hour,
        t?.minute ?? _started.minute,
      );
    });
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await ref.read(maintenanceRepositoryProvider).startWork(
            ticketId: widget.ticketId,
            startedAt: _started,
            notes: _notes.text,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Mark work as started'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Actual start'),
            subtitle: Text(_started.toLocal().toString().substring(0, 16)),
            trailing: const Icon(Icons.schedule),
            onTap: _pick,
          ),
          TextField(
            controller: _notes,
            decoration: const InputDecoration(
              labelText: 'Dispatch notes (optional)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Start work'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Complete work
// ---------------------------------------------------------------------------
class _CompleteWorkDialog extends ConsumerStatefulWidget {
  const _CompleteWorkDialog({required this.ticket});

  final MaintenanceTicket ticket;

  @override
  ConsumerState<_CompleteWorkDialog> createState() =>
      _CompleteWorkDialogState();
}

class _CompleteWorkDialogState extends ConsumerState<_CompleteWorkDialog> {
  final _notes = TextEditingController();
  final _cost = TextEditingController();
  final List<Uint8List> _photos = [];
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    _cost.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
      maxWidth: 1600,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _photos.add(bytes));
  }

  Future<void> _submit() async {
    final cost = double.tryParse(_cost.text);
    if (_notes.text.trim().isEmpty || cost == null) {
      showAppSnack(context, 'Notes and actual cost are required', error: true);
      return;
    }
    if (_photos.isEmpty) {
      showAppSnack(context, 'Add at least one completion photo', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final unitFolder = widget.ticket.unitId ?? 'common';
      await ref.read(maintenanceRepositoryProvider).completeWork(
            ticketId: widget.ticket.id,
            completionNotes: _notes.text,
            actualCostKes: cost,
            propertyId: widget.ticket.propertyId,
            unitIdForPhotos: unitFolder,
            completionPhotos: _photos,
            photoExts: List.filled(_photos.length, 'jpg'),
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Log completed work'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _notes,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Completion notes (required)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _cost,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Actual cost (KES)',
              ),
            ),
            const SizedBox(height: 12),
            Text('Proof photos',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < _photos.length; i++)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      _photos[i],
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _pickPhoto,
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving…' : 'Mark done'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Verify
// ---------------------------------------------------------------------------
class _VerifyTicketDialog extends ConsumerStatefulWidget {
  const _VerifyTicketDialog({required this.ticketId});

  final String ticketId;

  @override
  ConsumerState<_VerifyTicketDialog> createState() =>
      _VerifyTicketDialogState();
}

class _VerifyTicketDialogState extends ConsumerState<_VerifyTicketDialog> {
  int _rating = 4;
  final _notes = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await ref.read(maintenanceRepositoryProvider).verifyTicket(
            ticketId: widget.ticketId,
            rating: _rating,
            notes: _notes.text,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Verify & close ticket'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Contractor rating',
              style: TextStyle(fontWeight: FontWeight.w700)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (i) {
              final star = i + 1;
              return IconButton(
                onPressed: () => setState(() => _rating = star),
                icon: Icon(
                  star <= _rating ? Icons.star : Icons.star_border,
                  color: AppColors.accent,
                ),
              );
            }),
          ),
          TextField(
            controller: _notes,
            decoration: const InputDecoration(
              labelText: 'Final verification notes',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Verify & close'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Reject
// ---------------------------------------------------------------------------
class _RejectWorkDialog extends ConsumerStatefulWidget {
  const _RejectWorkDialog({required this.ticketId});

  final String ticketId;

  @override
  ConsumerState<_RejectWorkDialog> createState() => _RejectWorkDialogState();
}

class _RejectWorkDialogState extends ConsumerState<_RejectWorkDialog> {
  final _reason = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_reason.text.trim().isEmpty) {
      showAppSnack(context, 'Describe the fix needed', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(maintenanceRepositoryProvider).rejectWork(
            ticketId: widget.ticketId,
            reason: _reason.text,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Reject work / request fix'),
      content: TextField(
        controller: _reason,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Rejection reason / fix needed',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Send back to in progress'),
        ),
      ],
    );
  }
}
