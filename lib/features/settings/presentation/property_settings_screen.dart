import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/theme/theme_mode_provider.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/features/rent/data/rent_repository.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

/// Phone-style settings hub: groups open focused detail pages.
class PropertySettingsScreen extends ConsumerWidget {
  const PropertySettingsScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final property = ref.watch(propertyProvider(propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/'),
          ),
          title: const Text('Settings'),
        ),
        body: property.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Text('$e', style: TextStyle(color: AppColors.danger)),
          ),
          data: (p) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              Text(
                p.name,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Property settings',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              GlowCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _SettingsNavTile(
                      icon: Icons.palette_outlined,
                      title: 'Appearance',
                      subtitle: 'Light or dark theme',
                      onTap: () => _open(
                        context,
                        const _AppearancePage(),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingsNavTile(
                      icon: Icons.notifications_active_outlined,
                      title: 'Rent & reminders',
                      subtitle: 'Due by the 5th · notices',
                      onTap: () => _open(
                        context,
                        _RentRemindersPage(propertyId: propertyId),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingsNavTile(
                      icon: Icons.payments_outlined,
                      title: 'Payments',
                      subtitle: 'Extra payments · partial promises',
                      onTap: () => _open(
                        context,
                        _PaymentsPage(propertyId: propertyId),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingsNavTile(
                      icon: Icons.apartment_outlined,
                      title: 'Building profile',
                      subtitle: 'Paybill, till, address',
                      onTap: () => _open(
                        context,
                        _BuildingProfilePage(propertyId: propertyId),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingsNavTile(
                      icon: Icons.sms_outlined,
                      title: 'Notifications',
                      subtitle: 'In-app notices',
                      onTap: () => _open(
                        context,
                        const _NotificationsPage(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => page),
    );
  }
}

class _AppearancePage extends ConsumerWidget {
  const _AppearancePage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Appearance')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            GlowCard(
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Light theme'),
                subtitle: const Text('White base with cyan accents'),
                value: ref.watch(themeModeProvider) == ThemeMode.light,
                onChanged: (v) => ref
                    .read(themeModeProvider.notifier)
                    .setMode(v ? ThemeMode.light : ThemeMode.dark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsNavTile extends StatelessWidget {
  const _SettingsNavTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.accent),
      title: Text(title, style: TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle, style: TextStyle(color: AppColors.muted)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

class _RentRemindersPage extends ConsumerStatefulWidget {
  const _RentRemindersPage({required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<_RentRemindersPage> createState() => _RentRemindersPageState();
}

class _RentRemindersPageState extends ConsumerState<_RentRemindersPage> {
  int? _reminderDay;
  bool _saving = false;
  bool _notifying = false;

  Future<void> _save() async {
    final day = _reminderDay;
    if (day == null) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(propertyRepositoryProvider)
          .updateReminderDay(widget.propertyId, day);
      ref.invalidate(propertyProvider(widget.propertyId));
      if (mounted) showAppSnack(context, 'Reminder day saved');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sendMonthStart() async {
    setState(() => _notifying = true);
    try {
      final n = await ref
          .read(rentRepositoryProvider)
          .notifyMonthRentDue(widget.propertyId);
      if (mounted) {
        showAppSnack(
          context,
          n == 0
              ? 'All tenants already notified for this month'
              : 'Sent month-start notice to $n tenant(s)',
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _notifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final property = ref.watch(propertyProvider(widget.propertyId));
    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Rent & reminders')),
        body: property.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (p) {
            _reminderDay ??= p.rentReminderDay;
            final day = _reminderDay ?? p.rentReminderDay;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              children: [
                GlowCard(
                  glowColor: AppColors.accent,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rent is due by the 5th of every month',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'On the 1st, all tenants get an automatic notice. '
                        'Mid-month nudge day (balance-aware): day $day.',
                        style:
                            TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      Slider(
                        value: day.toDouble(),
                        min: 1,
                        max: 28,
                        divisions: 27,
                        label: '$day',
                        onChanged: (v) =>
                            setState(() => _reminderDay = v.round()),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton(
                          onPressed: _saving ? null : _save,
                          child: _saving
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Text('Save nudge day'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _notifying ? null : _sendMonthStart,
                  icon: const Icon(Icons.campaign_outlined),
                  label: Text(
                    _notifying
                        ? 'Sending…'
                        : 'Send month-start notice to all tenants',
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => context.push(
                    '/properties/${widget.propertyId}/reminders/compose',
                  ),
                  icon: const Icon(Icons.sms_outlined),
                  label: const Text('Compose / Send Reminders'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PaymentsPage extends ConsumerStatefulWidget {
  const _PaymentsPage({required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<_PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends ConsumerState<_PaymentsPage> {
  bool? _allowSettled;
  bool? _allowPartial;
  bool _busy = false;

  Future<void> _toggleSettled(bool value) async {
    setState(() {
      _allowSettled = value;
      _busy = true;
    });
    try {
      await ref
          .read(propertyRepositoryProvider)
          .updateAllowSettledSubmissions(widget.propertyId, value);
      ref.invalidate(propertyProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(
          context,
          value
              ? 'Tenants can submit even after clearing rent'
              : 'Extra payments closed for settled tenants',
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePartial(bool value) async {
    setState(() {
      _allowPartial = value;
      _busy = true;
    });
    try {
      await ref
          .read(propertyRepositoryProvider)
          .updateAllowPartialPromises(widget.propertyId, value);
      ref.invalidate(propertyProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(
          context,
          value
              ? 'Tenants may promise a date when paying partially'
              : 'Partial payments require full balance only',
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final property = ref.watch(propertyProvider(widget.propertyId));
    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Payments')),
        body: property.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (Property p) {
            _allowSettled ??= p.allowSettledSubmissions;
            _allowPartial ??= p.allowPartialPromises;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              children: [
                GlowCard(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow extra payments this month'),
                    subtitle: const Text(
                      'Lets settled tenants submit again until you turn this off',
                    ),
                    value: _allowSettled ?? p.allowSettledSubmissions,
                    onChanged: _busy ? null : _toggleSettled,
                  ),
                ),
                GlowCard(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow partial payment promises'),
                    subtitle: const Text(
                      'Tenants who pay part of rent must pick a date to clear the balance',
                    ),
                    value: _allowPartial ?? p.allowPartialPromises,
                    onChanged: _busy ? null : _togglePartial,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Balance auto-fill on tenant submit is always on.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BuildingProfilePage extends ConsumerStatefulWidget {
  const _BuildingProfilePage({required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<_BuildingProfilePage> createState() =>
      _BuildingProfilePageState();
}

class _BuildingProfilePageState extends ConsumerState<_BuildingProfilePage> {
  final _paybill = TextEditingController();
  final _till = TextEditingController();
  final _address = TextEditingController();
  final _town = TextEditingController();
  final _county = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _paybill.dispose();
    _till.dispose();
    _address.dispose();
    _town.dispose();
    _county.dispose();
    super.dispose();
  }

  void _hydrate(Property p) {
    if (_loaded) return;
    _loaded = true;
    _paybill.text = p.paybill ?? '';
    _till.text = p.tillNumber ?? '';
    _address.text = p.address ?? '';
    _town.text = p.town ?? '';
    _county.text = p.county ?? '';
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(propertyRepositoryProvider).updateBuildingProfile(
            propertyId: widget.propertyId,
            paybill: _paybill.text,
            tillNumber: _till.text,
            address: _address.text,
            town: _town.text,
            county: _county.text,
          );
      ref.invalidate(propertyProvider(widget.propertyId));
      if (mounted) showAppSnack(context, 'Building profile saved');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final property = ref.watch(propertyProvider(widget.propertyId));
    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Building profile')),
        body: property.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (p) {
            _hydrate(p);
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              children: [
                GlowCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Name is set when the property is created',
                        style:
                            TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                TextField(
                  controller: _paybill,
                  decoration: const InputDecoration(labelText: 'Paybill'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _till,
                  decoration: const InputDecoration(labelText: 'Till number'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _address,
                  decoration: const InputDecoration(labelText: 'Address'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _town,
                  decoration: const InputDecoration(labelText: 'Town'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _county,
                  decoration: const InputDecoration(labelText: 'County'),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save profile'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NotificationsPage extends StatelessWidget {
  const _NotificationsPage();

  @override
  Widget build(BuildContext context) {
    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Notifications')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            GlowCard(
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('In-app notices'),
                subtitle: const Text(
                  'Rent reminders and month-start notices appear in the tenant Notices tab',
                ),
                value: true,
                onChanged: null,
              ),
            ),
            GlowCard(
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('SMS / USSD alerts'),
                subtitle: const Text('Coming soon'),
                value: false,
                onChanged: null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
