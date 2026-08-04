import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/neon/neon_client.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/theme/theme_mode_provider.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/core/utils/mpesa_parser.dart';
import 'package:property_manager/core/utils/promise_date_window.dart';
import 'package:property_manager/features/auth/data/auth_repository.dart';
import 'package:property_manager/features/tenant_portal/data/tenant_portal_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';
import 'package:property_manager/shared/widgets/password_field.dart';

class TenantPortalScreen extends ConsumerStatefulWidget {
  const TenantPortalScreen({super.key});

  @override
  ConsumerState<TenantPortalScreen> createState() => _TenantPortalScreenState();
}

class _TenantPortalScreenState extends ConsumerState<TenantPortalScreen> {
  int _index = 0;
  final _currentPassword = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _savingPassword = false;

  @override
  void dispose() {
    _currentPassword.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(tenantPortalDataProvider);
    await ref.read(tenantPortalDataProvider.future);
  }

  Future<void> _changePassword() async {
    if (_currentPassword.text.isEmpty ||
        _password.text.length < 6 ||
        _password.text != _confirm.text) {
      showAppSnack(
        context,
        'Enter current password; new passwords must match (min 6 chars)',
        error: true,
      );
      return;
    }
    setState(() => _savingPassword = true);
    try {
      await ref.read(neonClientProvider).changePassword(
            currentPassword: _currentPassword.text,
            newPassword: _password.text,
          );
      _currentPassword.clear();
      _password.clear();
      _confirm.clear();
      if (mounted) showAppSnack(context, 'Password updated');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _savingPassword = false);
    }
  }

  Color _submissionColor(SubmissionStatus s) {
    switch (s) {
      case SubmissionStatus.pending:
        return AppColors.accent;
      case SubmissionStatus.confirmed:
        return AppColors.accentGreen;
      case SubmissionStatus.rejected:
        return AppColors.danger;
    }
  }

  Color _ticketColor(TicketStatus s) {
    switch (s) {
      case TicketStatus.open:
        return AppColors.danger;
      case TicketStatus.assigned:
      case TicketStatus.inProgress:
        return AppColors.accent;
      case TicketStatus.done:
      case TicketStatus.verified:
        return AppColors.accentGreen;
      case TicketStatus.cancelled:
        return AppColors.muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(tenantPortalDataProvider);

    const titles = ['My Home', 'Rent', 'Requests', 'Notices', 'Profile'];

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                titles[_index],
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                'Tenant portal',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: ref.watch(themeModeProvider) == ThemeMode.light
                  ? 'Switch to dark'
                  : 'Switch to light',
              onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
              icon: Icon(
                ref.watch(themeModeProvider) == ThemeMode.light
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Sign out',
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: dataAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text('$e',
                    style: TextStyle(color: AppColors.danger)),
              ),
            ],
          ),
          data: (data) => RefreshIndicator(
            onRefresh: _refresh,
            child: IndexedStack(
              index: _index,
              children: [
                _homeTab(data),
                _rentTab(data),
                _requestsTab(data),
                _noticesTab(data),
                _profileTab(data),
              ],
            ),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.accent.withValues(alpha: 0.25),
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.payments_outlined),
              label: 'Rent',
            ),
            NavigationDestination(
              icon: Icon(Icons.build_outlined),
              label: 'Requests',
            ),
            NavigationDestination(
              icon: Icon(Icons.campaign_outlined),
              label: 'Notices',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Home / Lease
  // ---------------------------------------------------------------------------
  Widget _homeTab(TenantPortalData d) {
    if (!d.hasLease) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          Text(
            d.tenant?.fullName ?? 'Welcome',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
          ),
          const SizedBox(height: 10),
          Text(
            'No active lease yet. Your landlord will assign you a unit.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
        ],
      );
    }
    final ty = d.tenancy!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        Text(
          'My Home',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.accent,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          'Your lease — not a landlord building list',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        GlowCard(
          glowColor: AppColors.accentGreen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d.propertyName ?? 'Your home',
                style:
                    TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
              ),
              const SizedBox(height: 4),
              Text('Unit ${d.unitCode ?? '—'}',
                  style: TextStyle(color: AppColors.accentGreen)),
              const SizedBox(height: 12),
              _kv('Monthly rent', formatKes(ty.rentKesSnapshot)),
              if (ty.depositKes != null)
                _kv('Deposit',
                    '${formatKes(ty.depositKes!)} · ${ty.depositPaid ? 'paid' : 'unpaid'}'),
              _kv('Move-in',
                  ty.startDate.toIso8601String().split('T').first),
            ],
          ),
        ),
        const SectionHeader(title: 'Pay rent to'),
        GlowCard(
          glowColor: AppColors.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kv('Paybill', (d.paybill ?? '').isEmpty ? '—' : d.paybill!),
              _kv('Till',
                  (d.tillNumber ?? '').isEmpty ? '—' : d.tillNumber!),
              const SizedBox(height: 6),
              Text(
                'After paying, go to the Rent tab and submit your M-Pesa message so your landlord can confirm it.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Rent
  // ---------------------------------------------------------------------------
  Widget _rentTab(TenantPortalData d) {
    if (!d.hasLease) {
      return _noLease();
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        Row(
          children: [
            Expanded(
              child: _miniStat('Balance due', formatKes(d.totalDueKes),
                  d.totalDueKes > 0 ? AppColors.danger : AppColors.accentGreen),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _miniStat(
                  'Paid to date', formatKes(d.totalPaidKes), AppColors.text),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          onPressed: d.canSubmitPayment ? () => _submitPaymentDialog(d) : null,
          icon: const Icon(Icons.upload_outlined),
          label: Text(
            d.canSubmitPayment
                ? 'Submit M-Pesa payment'
                : 'Rent cleared for this month',
          ),
        ),
        if (!d.canSubmitPayment) ...[
          const SizedBox(height: 8),
          Text(
            'You have paid this month\'s rent. Submissions reopen next month, or when your landlord allows extra payments.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
        const SectionHeader(title: 'My submissions'),
        if (d.submissions.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No submissions yet.',
                style: TextStyle(color: AppColors.muted)),
          )
        else
          ...d.submissions.map(
            (s) => GlowCard(
              glowColor: _submissionColor(s.status),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.parsedAmountKes != null
                              ? formatKes(s.parsedAmountKes!)
                              : 'Amount pending review',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      StatusChip(
                        label: s.status.name,
                        color: _submissionColor(s.status),
                      ),
                    ],
                  ),
                  if (s.parsedReceipt != null)
                    Text('Receipt: ${s.parsedReceipt}',
                        style: TextStyle(color: AppColors.muted)),
                  Text(
                    s.createdAt.toIso8601String().split('T').first,
                    style:
                        TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        const SectionHeader(title: 'Invoices'),
        if (d.invoices.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No invoices yet.',
                style: TextStyle(color: AppColors.muted)),
          )
        else
          ...d.invoices.map(
            (inv) => GlowCard(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      monthLabel(inv.periodYear, inv.periodMonth),
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${formatKes(inv.amountPaidKes)} / ${formatKes(inv.amountKes)}',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _submitPaymentDialog(TenantPortalData d) async {
    final balance = d.currentMonthInvoice?.balanceKes ?? d.totalDueKes;
    final inv = d.currentMonthInvoice;
    final entry = await showDialog<_SubmissionEntry>(
      context: context,
      builder: (_) => _SubmitPaymentDialog(
        remainingBalance: balance,
        periodYear: inv?.periodYear ?? DateTime.now().year,
        periodMonth: inv?.periodMonth ?? DateTime.now().month,
        allowPartialPromises: d.allowPartialPromises,
        allowSettledSubmissions: d.allowSettledSubmissions,
      ),
    );
    if (entry == null) return;
    try {
      await ref.read(tenantPortalRepositoryProvider).submitPayment(
            tenancyId: d.tenancy!.id,
            rawMessage: entry.rawMessage,
            parsedAmountKes: entry.amount,
            parsedReceipt: entry.receipt,
            note: entry.note,
            promisedBalanceDueOn: entry.promisedBalanceDueOn,
          );
      ref.invalidate(tenantPortalDataProvider);
      if (mounted) {
        showAppSnack(context, 'Submitted — awaiting landlord confirmation');
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    }
  }

  // ---------------------------------------------------------------------------
  // Requests (maintenance)
  // ---------------------------------------------------------------------------
  Widget _requestsTab(TenantPortalData d) {
    if (!d.hasLease) return _noLease();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        ElevatedButton.icon(
          onPressed: () async {
            await context.push('/tenant-portal/new-ticket');
            ref.invalidate(tenantPortalDataProvider);
          },
          icon: const Icon(Icons.add),
          label: const Text('Raise a request'),
        ),
        const SectionHeader(title: 'My requests'),
        if (d.tickets.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No maintenance requests yet.',
                style: TextStyle(color: AppColors.muted)),
          )
        else
          ...d.tickets.map(
            (t) => GlowCard(
              glowColor: _ticketColor(t.status),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.title,
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                      ),
                      StatusChip(
                        label:
                            ticketStatusToDb(t.status).replaceAll('_', ' '),
                        color: _ticketColor(t.status),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${t.category} · ${t.severity.name}',
                      style: TextStyle(color: AppColors.muted)),
                  if ((t.description ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(t.description!),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Notices
  // ---------------------------------------------------------------------------
  Widget _noticesTab(TenantPortalData d) {
        final reminders = d.notifications.where((n) {
          final t = n['type'] as String?;
          return t == 'rent_reminder' ||
              t == 'custom_notice' ||
              t == 'month_rent_notice' ||
              t == 'maintenance_update';
        }).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        const SectionHeader(title: 'Reminders & notices'),
        if (reminders.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No rent reminders right now.',
                style: TextStyle(color: AppColors.muted)),
          )
        else
          ...reminders.map(
            (n) => GlowCard(
              glowColor: AppColors.accentGreen,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.notifications_active_outlined,
                          size: 18, color: AppColors.accentGreen),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          n['title'] as String? ?? 'Notice',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  if ((n['body'] as String?)?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 6),
                    Text(n['body'] as String),
                  ],
                ],
              ),
            ),
          ),
        const SectionHeader(title: 'Announcements'),
        if (d.announcements.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No announcements from your landlord yet.',
                style: TextStyle(color: AppColors.muted)),
          )
        else
          ...d.announcements.map(
            (a) => GlowCard(
              glowColor: AppColors.accent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.title,
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 16)),
                  if ((a.body ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(a.body!),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    a.createdAt.toIso8601String().split('T').first,
                    style:
                        TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Profile
  // ---------------------------------------------------------------------------
  Widget _profileTab(TenantPortalData d) {
    final t = d.tenant;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        GlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t?.fullName ?? 'Tenant',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 20)),
              const SizedBox(height: 10),
              if (t != null) _kv('Phone', t.phone),
              if ((t?.email ?? '').isNotEmpty) _kv('Email', t!.email!),
              if ((t?.nationalId ?? '').isNotEmpty)
                _kv('National ID', t!.nationalId!),
            ],
          ),
        ),
        const SectionHeader(
          title: 'Change password',
          subtitle: 'Your initial password was your phone digits',
        ),
        PasswordField(
          controller: _currentPassword,
          labelText: 'Current password',
        ),
        const SizedBox(height: 12),
        PasswordField(
          controller: _password,
          labelText: 'New password',
        ),
        const SizedBox(height: 12),
        PasswordField(
          controller: _confirm,
          labelText: 'Confirm password',
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: _savingPassword ? null : _changePassword,
          child: _savingPassword
              ? const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Update password'),
        ),
      ],
    );
  }

  Widget _noLease() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        SizedBox(height: 60),
        Center(
          child: Text(
            'This section unlocks once your landlord assigns you a unit.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
        ),
      ],
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(k, style: TextStyle(color: AppColors.muted)),
          ),
          Expanded(
            child: Text(v, style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
    return GlowCard(
      glowColor: color,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: AppColors.muted)),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
        ],
      ),
    );
  }
}

class _SubmissionEntry {
  const _SubmissionEntry({
    this.rawMessage,
    this.amount,
    this.receipt,
    this.note,
    this.promisedBalanceDueOn,
  });

  final String? rawMessage;
  final double? amount;
  final String? receipt;
  final String? note;
  final DateTime? promisedBalanceDueOn;
}

class _SubmitPaymentDialog extends StatefulWidget {
  const _SubmitPaymentDialog({
    required this.remainingBalance,
    required this.periodYear,
    required this.periodMonth,
    required this.allowPartialPromises,
    required this.allowSettledSubmissions,
  });

  final double remainingBalance;
  final int periodYear;
  final int periodMonth;
  final bool allowPartialPromises;
  final bool allowSettledSubmissions;

  @override
  State<_SubmitPaymentDialog> createState() => _SubmitPaymentDialogState();
}

class _SubmitPaymentDialogState extends State<_SubmitPaymentDialog> {
  final _message = TextEditingController();
  late final TextEditingController _amount;
  final _note = TextEditingController();
  String? _receipt;
  DateTime? _promiseDate;
  late final List<DateTime> _allowedDates;

  @override
  void initState() {
    super.initState();
    final bal = widget.remainingBalance;
    _amount = TextEditingController(
      text: bal > 0 ? bal.toStringAsFixed(0) : '',
    );
    _allowedDates = PromiseDateWindow.allowedDates(
      today: DateTime.now(),
      periodYear: widget.periodYear,
      periodMonth: widget.periodMonth,
    );
  }

  @override
  void dispose() {
    _message.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _amountValue => double.tryParse(_amount.text) ?? 0;

  bool get _isPartial =>
      widget.remainingBalance > 0 &&
      _amountValue > 0 &&
      _amountValue < widget.remainingBalance - 0.009;

  void _parse(String value) {
    final result = MpesaParser.parse(value);
    setState(() {
      if (result.amountKes != null) {
        _amount.text = result.amountKes!.toStringAsFixed(0);
      }
      _receipt = result.receipt;
      if (!_isPartial) _promiseDate = null;
    });
  }

  void _submit() {
    final raw = _message.text.trim();
    final amount = double.tryParse(_amount.text);
    if (raw.isEmpty && (amount == null || amount <= 0)) {
      showAppSnack(context, 'Paste your M-Pesa message or enter an amount',
          error: true);
      return;
    }
    if (amount != null && amount > 0) {
      final bal = widget.remainingBalance;
      if (!widget.allowSettledSubmissions &&
          bal > 0 &&
          amount > bal + 0.5) {
        showAppSnack(
          context,
          'Amount cannot exceed balance remaining (${formatKes(bal)})',
          error: true,
        );
        return;
      }
      final partial = bal > 0 && amount < bal - 0.009;
      if (partial) {
        if (!widget.allowPartialPromises) {
          showAppSnack(
            context,
            'Partial payments are closed; please pay the full balance.',
            error: true,
          );
          return;
        }
        if (_allowedDates.isEmpty) {
          showAppSnack(
            context,
            'Partial payments are closed; please pay the full balance.',
            error: true,
          );
          return;
        }
        if (_promiseDate == null) {
          showAppSnack(
            context,
            'Select a date to complete the remaining balance',
            error: true,
          );
          return;
        }
      }
    }
    Navigator.of(context).pop(
      _SubmissionEntry(
        rawMessage: raw.isEmpty ? null : raw,
        amount: amount,
        receipt: _receipt,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        promisedBalanceDueOn: _isPartial ? _promiseDate : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Submit M-Pesa payment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Balance remaining: ${formatKes(widget.remainingBalance)}',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Paste M-Pesa message',
                helperText: 'We auto-detect the amount + receipt',
              ),
              onChanged: _parse,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Amount (KES)'),
              onChanged: (_) => setState(() {
                if (!_isPartial) _promiseDate = null;
              }),
            ),
            if (_receipt != null) ...[
              const SizedBox(height: 8),
              Text('Receipt: $_receipt',
                  style: TextStyle(color: AppColors.accentGreen)),
            ],
            if (_isPartial && widget.allowPartialPromises) ...[
              const SizedBox(height: 16),
              Text(
                'Complete balance by',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Choose a date 1–2 weeks out. All rent must be cleared by the end of the third week (day 21). Standard due day remains the 5th.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              if (_allowedDates.isEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Partial payments are closed; please pay the full balance.',
                  style: TextStyle(color: AppColors.danger, fontSize: 13),
                ),
              ] else ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _allowedDates.map((d) {
                    final selected = _promiseDate != null &&
                        _promiseDate!.year == d.year &&
                        _promiseDate!.month == d.month &&
                        _promiseDate!.day == d.day;
                    return ChoiceChip(
                      label: Text('${d.day}/${d.month}'),
                      selected: selected,
                      onSelected: (_) => setState(() => _promiseDate = d),
                    );
                  }).toList(),
                ),
              ],
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Submit'),
        ),
      ],
    );
  }
}
