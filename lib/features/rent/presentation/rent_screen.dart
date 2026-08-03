import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/core/utils/mpesa_parser.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/features/rent/data/rent_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';
import 'package:property_manager/shared/widgets/tab_search_field.dart';

class RentScreen extends ConsumerStatefulWidget {
  const RentScreen({
    super.key,
    required this.propertyId,
    this.embedded = false,
  });

  final String propertyId;
  final bool embedded;

  @override
  ConsumerState<RentScreen> createState() => _RentScreenState();
}

enum _RentTab { pending, partial, paid }

class _RentScreenState extends ConsumerState<RentScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _successPulse;
  _RentTab _tab = _RentTab.pending;
  bool _catchUpRan = false;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _successPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    // Client-driven catch-up: make sure this month's invoices exist.
    WidgetsBinding.instance.addPostFrameCallback((_) => _runCatchUp());
  }

  @override
  void dispose() {
    _search.dispose();
    _successPulse.dispose();
    super.dispose();
  }

  Future<void> _runCatchUp() async {
    if (_catchUpRan) return;
    _catchUpRan = true;
    try {
      final count = await ref
          .read(rentRepositoryProvider)
          .ensureCurrentMonthInvoices(widget.propertyId);
      if (count > 0) {
        ref.invalidate(invoicesProvider(widget.propertyId));
      }
    } catch (_) {
      // Non-fatal: the ledger still renders any existing invoices.
    }

    // Month-start notice to ALL tenants (due by the 5th), deduped in RPC.
    try {
      await ref
          .read(rentRepositoryProvider)
          .notifyMonthRentDue(widget.propertyId);
    } catch (_) {
      // Non-fatal until migration 011 is applied.
    }

    // Auto-fire balance-aware reminders once we're on/after the configured day.
    try {
      final property =
          await ref.read(propertyProvider(widget.propertyId).future);
      if (DateTime.now().day >= property.rentReminderDay) {
        await ref
            .read(rentRepositoryProvider)
            .sendRentReminders(widget.propertyId);
      }
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<void> _sendReminders() async {
    if (!mounted) return;
    context.push('/properties/${widget.propertyId}/reminders/compose');
  }

  Future<void> _recordPayment(RentInvoice invoice) async {
    final remaining = invoice.balanceKes;
    if (remaining <= 0) {
      showAppSnack(context, 'Already paid');
      return;
    }
    final entry = await showDialog<_PaymentEntry>(
      context: context,
      builder: (_) => _RecordPaymentDialog(remaining: remaining),
    );
    if (entry == null) return;
    try {
      await ref.read(rentRepositoryProvider).recordPayment(
            invoiceId: invoice.id,
            amountKes: entry.amount,
            method: entry.method,
            receipt: entry.receipt,
          );
      ref.invalidate(invoicesProvider(widget.propertyId));
      await _successPulse.forward(from: 0);
      if (mounted) showAppSnack(context, 'Payment recorded');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    }
  }

  Color _statusColor(InvoiceStatus s) {
    switch (s) {
      case InvoiceStatus.paid:
        return AppColors.accentGreen;
      case InvoiceStatus.partial:
        return AppColors.accent;
      case InvoiceStatus.overdue:
        return AppColors.danger;
      default:
        return AppColors.muted;
    }
  }

  Widget _invoiceCard(RentInvoice inv, {required bool emphasizeBalance}) {
    return ScaleTransition(
      scale: Tween(begin: 1.0, end: 1.03).animate(
        CurvedAnimation(parent: _successPulse, curve: Curves.easeOutBack),
      ),
      child: GlowCard(
        glowColor: _statusColor(inv.status),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${inv.unitCode ?? 'Unit'} · ${inv.tenantName ?? 'Tenant'}',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                StatusChip(
                  label: inv.status.name,
                  color: _statusColor(inv.status),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              monthLabel(inv.periodYear, inv.periodMonth),
              style: TextStyle(color: AppColors.muted),
            ),
            if (emphasizeBalance) ...[
              const SizedBox(height: 6),
              Text(
                'Paid ${formatKes(inv.amountPaidKes)} / ${formatKes(inv.amountKes)}',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 4),
              Text(
                'Balance remaining: ${formatKes(inv.balanceKes)}',
                style: TextStyle(
                  color: AppColors.danger,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              if (inv.balanceDueOn != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Balance due by ${inv.balanceDueOn!.toIso8601String().split('T').first}',
                  style: TextStyle(
                    color: AppColors.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ] else
              Text(
                '${formatKes(inv.amountPaidKes)} / ${formatKes(inv.amountKes)}'
                '${inv.balanceKes > 0 ? '  ·  ${formatKes(inv.balanceKes)} due' : ''}',
                style: TextStyle(color: AppColors.muted),
              ),
            if (inv.status != InvoiceStatus.paid &&
                inv.status != InvoiceStatus.cancelled)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _recordPayment(inv),
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: const Text('Record payment'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool _matchesInvoice(RentInvoice inv, String q) {
    if (q.isEmpty) return true;
    final hay = [
      inv.tenantName ?? '',
      inv.unitCode ?? '',
      monthLabel(inv.periodYear, inv.periodMonth),
      inv.status.name,
      '${inv.periodYear}',
      '${inv.periodMonth}',
    ].join(' ').toLowerCase();
    return hay.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(invoicesProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar:
            widget.embedded ? null : AppBar(title: const Text('Rent ledger')),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(invoicesProvider(widget.propertyId));
            ref.invalidate(pendingSubmissionsProvider(widget.propertyId));
            await ref.read(invoicesProvider(widget.propertyId).future);
          },
          child: invoices.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('$e'),
                ),
              ],
            ),
            data: (list) {
              final pending = list
                  .where((i) => !i.isSettled && i.amountPaidKes == 0)
                  .toList();
              final partial = list
                  .where((i) => i.amountPaidKes > 0 && i.balanceKes > 0)
                  .toList();
              final paidOnly =
                  list.where((i) => i.status == InvoiceStatus.paid).toList();

              final q = _search.text.trim().toLowerCase();
              List<RentInvoice> shown;
              String emptyMsg;
              switch (_tab) {
                case _RentTab.pending:
                  shown = pending.where((i) => _matchesInvoice(i, q)).toList();
                  emptyMsg = q.isEmpty
                      ? 'No unpaid rent. Everyone has paid something or is settled.'
                      : 'No pending invoices match your search';
                case _RentTab.partial:
                  shown = partial.where((i) => _matchesInvoice(i, q)).toList();
                  emptyMsg = q.isEmpty
                      ? 'No partial payments. Tenants here still owe a balance.'
                      : 'No partial invoices match your search';
                case _RentTab.paid:
                  shown =
                      paidOnly.where((i) => _matchesInvoice(i, q)).toList();
                  emptyMsg = q.isEmpty
                      ? 'No fully paid invoices yet.'
                      : 'No paid invoices match your search';
              }

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                children: [
                  TabSearchField(
                    controller: _search,
                    hintText: 'Search tenant, unit, period…',
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  _PendingSubmissionsSection(propertyId: widget.propertyId),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _sendReminders,
                      icon: const Icon(Icons.sms_outlined),
                      label: const Text('Compose / Send Reminders'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<_RentTab>(
                    segments: [
                      ButtonSegment(
                        value: _RentTab.pending,
                        label: Text('Pending (${pending.length})'),
                        icon: const Icon(Icons.hourglass_bottom),
                      ),
                      ButtonSegment(
                        value: _RentTab.partial,
                        label: Text('Partial (${partial.length})'),
                        icon: const Icon(Icons.pie_chart_outline),
                      ),
                      ButtonSegment(
                        value: _RentTab.paid,
                        label: Text('Paid (${paidOnly.length})'),
                        icon: const Icon(Icons.check_circle_outline),
                      ),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (s) => setState(() => _tab = s.first),
                  ),
                  const SizedBox(height: 12),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 40, 4, 0),
                      child: Text(
                        emptyMsg,
                        textAlign: TextAlign.center,
                        style:
                            TextStyle(color: AppColors.muted, height: 1.5),
                      ),
                    )
                  else
                    ...shown.map(
                      (inv) => _invoiceCard(
                        inv,
                        emphasizeBalance: _tab == _RentTab.partial,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PaymentEntry {
  const _PaymentEntry({
    required this.amount,
    required this.method,
    this.receipt,
  });

  final double amount;
  final String method;
  final String? receipt;
}

class _RecordPaymentDialog extends StatefulWidget {
  const _RecordPaymentDialog({required this.remaining});

  final double remaining;

  @override
  State<_RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<_RecordPaymentDialog> {
  late final TextEditingController _amount;
  final _message = TextEditingController();
  String _method = 'cash';
  String? _receipt;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: widget.remaining.toStringAsFixed(0));
  }

  @override
  void dispose() {
    _amount.dispose();
    _message.dispose();
    super.dispose();
  }

  void _parseMessage(String value) {
    final result = MpesaParser.parse(value);
    setState(() {
      _method = 'mpesa';
      if (result.amountKes != null) {
        _amount.text = result.amountKes!.toStringAsFixed(0);
      }
      _receipt = result.receipt;
    });
  }

  void _submit() {
    final amount = double.tryParse(_amount.text) ?? 0;
    if (amount <= 0) {
      showAppSnack(context, 'Enter an amount greater than 0', error: true);
      return;
    }
    Navigator.of(context).pop(
      _PaymentEntry(amount: amount, method: _method, receipt: _receipt),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Record payment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Balance due: ${formatKes(widget.remaining)}',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'cash',
                  label: Text('Cash'),
                  icon: Icon(Icons.payments_outlined),
                ),
                ButtonSegment(
                  value: 'mpesa',
                  label: Text('M-Pesa'),
                  icon: Icon(Icons.phone_android),
                ),
              ],
              selected: {_method},
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Amount (KES)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Paste M-Pesa message (optional)',
                helperText: 'Auto-fills amount + receipt',
              ),
              onChanged: _parseMessage,
            ),
            if (_receipt != null) ...[
              const SizedBox(height: 8),
              Text('Receipt: $_receipt',
                  style: TextStyle(color: AppColors.accentGreen)),
            ],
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
          child: const Text('Record'),
        ),
      ],
    );
  }
}

class _PendingSubmissionsSection extends ConsumerWidget {
  const _PendingSubmissionsSection({required this.propertyId});

  final String propertyId;

  Future<void> _confirm(
      BuildContext context, WidgetRef ref, PaymentSubmission sub) async {
    try {
      await ref.read(rentRepositoryProvider).confirmSubmission(sub);
      ref.invalidate(pendingSubmissionsProvider(propertyId));
      ref.invalidate(invoicesProvider(propertyId));
      if (context.mounted) showAppSnack(context, 'Payment confirmed');
    } catch (e) {
      if (context.mounted) {
        showAppSnack(context, e.toString(), error: true);
      }
    }
  }

  Future<void> _reject(
      BuildContext context, WidgetRef ref, PaymentSubmission sub) async {
    try {
      await ref.read(rentRepositoryProvider).rejectSubmission(sub.id);
      ref.invalidate(pendingSubmissionsProvider(propertyId));
      if (context.mounted) showAppSnack(context, 'Submission rejected');
    } catch (e) {
      if (context.mounted) {
        showAppSnack(context, e.toString(), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingAsync = ref.watch(pendingSubmissionsProvider(propertyId));
    return pendingAsync.maybeWhen(
      orElse: () => const SizedBox.shrink(),
      data: (subs) {
        if (subs.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Pending confirmations',
              subtitle: '${subs.length} tenant payment(s) awaiting review',
            ),
            ...subs.map(
              (sub) => GlowCard(
                glowColor: AppColors.accent,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${sub.unitCode ?? 'Unit'} · ${sub.tenantName ?? 'Tenant'}',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      sub.parsedAmountKes != null
                          ? formatKes(sub.parsedAmountKes!)
                          : 'Amount not detected',
                      style: TextStyle(
                        color: AppColors.accentGreen,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    if (sub.parsedReceipt != null)
                      Text('Receipt: ${sub.parsedReceipt}',
                          style: TextStyle(color: AppColors.muted)),
                    if ((sub.rawMessage ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        sub.rawMessage!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _reject(context, ref, sub),
                            icon: const Icon(Icons.close, size: 18),
                            label: const Text('Reject'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _confirm(context, ref, sub),
                            icon: const Icon(Icons.check, size: 18),
                            label: const Text('Confirm'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }
}
