import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';

class TenantRegistryScreen extends ConsumerStatefulWidget {
  const TenantRegistryScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<TenantRegistryScreen> createState() =>
      _TenantRegistryScreenState();
}

class _TenantRegistryScreenState extends ConsumerState<TenantRegistryScreen> {
  bool _showForm = false;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _alt = TextEditingController();
  final _id = TextEditingController();
  final _email = TextEditingController();
  final _kinName = TextEditingController();
  final _kinPhone = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _alt.dispose();
    _id.dispose();
    _email.dispose();
    _kinName.dispose();
    _kinPhone.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      showAppSnack(context, 'Name and phone are required', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(tenantRepositoryProvider).createTenant(
            propertyId: widget.propertyId,
            fullName: _name.text,
            phone: _phone.text,
            altPhone: _alt.text,
            nationalId: _id.text,
            email: _email.text,
            nextOfKinName: _kinName.text,
            nextOfKinPhone: _kinPhone.text,
          );
      ref.invalidate(tenantsProvider(widget.propertyId));
      _name.clear();
      _phone.clear();
      _alt.clear();
      _id.clear();
      _email.clear();
      _kinName.clear();
      _kinPhone.clear();
      setState(() => _showForm = false);
      if (mounted) showAppSnack(context, 'Tenant registered');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenants = ref.watch(tenantsProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Tenant registry'),
          actions: [
            IconButton(
              onPressed: () => setState(() => _showForm = !_showForm),
              icon: Icon(_showForm ? Icons.close : Icons.person_add),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () =>
              context.push('/properties/${widget.propertyId}/assign'),
          backgroundColor: AppColors.accent,
          foregroundColor: const Color(0xFF1A1200),
          icon: const Icon(Icons.link),
          label: const Text('Assign to unit'),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            if (_showForm) ...[
              const SectionHeader(
                title: 'New tenant',
                subtitle: 'ID, phone, and next of kin for trust',
              ),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Full name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _alt,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Alt phone'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _id,
                decoration: const InputDecoration(labelText: 'National ID'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _kinName,
                decoration: const InputDecoration(labelText: 'Next of kin'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _kinPhone,
                keyboardType: TextInputType.phone,
                decoration:
                    const InputDecoration(labelText: 'Next of kin phone'),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loading ? null : _create,
                child: _loading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save tenant'),
              ),
              const SizedBox(height: 24),
            ],
            const SectionHeader(title: 'Registered tenants'),
            tenants.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('$e', style: const TextStyle(color: AppColors.danger)),
              data: (list) {
                if (list.isEmpty) {
                  return const Text(
                    'No tenants yet.',
                    style: TextStyle(color: AppColors.muted),
                  );
                }
                return Column(
                  children: list
                      .map(
                        (t) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            t.fullName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${t.phone}${t.nationalId != null && t.nationalId!.isNotEmpty ? ' · ID ${t.nationalId}' : ''}',
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
