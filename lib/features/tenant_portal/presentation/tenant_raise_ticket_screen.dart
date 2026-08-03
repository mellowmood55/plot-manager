import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/tenant_portal/data/tenant_portal_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class TenantRaiseTicketScreen extends ConsumerStatefulWidget {
  const TenantRaiseTicketScreen({super.key});

  @override
  ConsumerState<TenantRaiseTicketScreen> createState() =>
      _TenantRaiseTicketScreenState();
}

class _TenantRaiseTicketScreenState
    extends ConsumerState<TenantRaiseTicketScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  String _category = 'plumbing';
  TicketSeverity _severity = TicketSeverity.medium;
  final List<Uint8List> _photos = [];
  bool _loading = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: source,
      imageQuality: 70,
      maxWidth: 1600,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _photos.add(bytes));
  }

  Future<void> _submit(TenantPortalData d) async {
    if (_title.text.trim().isEmpty) {
      showAppSnack(context, 'Add a short title', error: true);
      return;
    }
    if (d.unitId == null || d.propertyId == null || d.tenancy == null) {
      showAppSnack(context, 'No active unit found', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(tenantPortalRepositoryProvider).raiseTicket(
            propertyId: d.propertyId!,
            unitId: d.unitId!,
            tenancyId: d.tenancy!.id,
            category: _category,
            title: _title.text,
            description: _description.text,
            severity: _severity,
            photos: _photos,
          );
      ref.invalidate(tenantPortalDataProvider);
      if (mounted) {
        showAppSnack(context, 'Request sent to your landlord');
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
    final dataAsync = ref.watch(tenantPortalDataProvider);

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Raise a request')),
        body: dataAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (d) {
            if (!d.hasLease) {
              return Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'You need an active unit to raise a request.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              children: [
                GlowCard(
                  glowColor: AppColors.accentGreen,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Text(
                    'For unit ${d.unitCode ?? '—'}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  initialValue: _category,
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
                  initialValue: _severity,
                  decoration: const InputDecoration(labelText: 'Severity'),
                  items: TicketSeverity.values
                      .map(
                        (s) => DropdownMenuItem(value: s, child: Text(s.name)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _severity = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'Title (e.g. Leaking kitchen tap)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _description,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Describe the issue',
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Photos',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _pick(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera),
                      label: const Text('Camera'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Gallery'),
                    ),
                  ],
                ),
                if (_photos.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 88,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _photos.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, i) => ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          _photos[i],
                          width: 88,
                          height: 88,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _loading ? null : () => _submit(d),
                  child: _loading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Send request'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
