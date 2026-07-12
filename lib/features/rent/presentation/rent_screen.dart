import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/rent/data/rent_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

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

class _RentScreenState extends ConsumerState<RentScreen>
    with SingleTickerProviderStateMixin {
  bool _generating = false;
  late final AnimationController _successPulse;

  @override
  void initState() {
    super.initState();
    _successPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
  }

  @override
  void dispose() {
    _successPulse.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() => _generating = true);
    try {
      final now = DateTime.now();
      final count = await ref.read(rentRepositoryProvider).generateMonthlyInvoices(
            propertyId: widget.propertyId,
            year: now.year,
            month: now.month,
          );
      ref.invalidate(invoicesProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(
          context,
          count == 0
              ? 'Invoices already exist for this month'
              : 'Generated $count invoice(s)',
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _recordCash(RentInvoice invoice) async {
    final remaining = invoice.amountKes - invoice.amountPaidKes;
    if (remaining <= 0) {
      showAppSnack(context, 'Already paid');
      return;
    }
    try {
      await ref.read(rentRepositoryProvider).recordCashPayment(
            invoiceId: invoice.id,
            amountKes: remaining,
          );
      ref.invalidate(invoicesProvider(widget.propertyId));
      await _successPulse.forward(from: 0);
      if (mounted) showAppSnack(context, 'Cash payment recorded');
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

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(invoicesProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.embedded
            ? null
            : AppBar(
                title: const Text('Rent ledger'),
                actions: [
                  TextButton(
                    onPressed: _generating ? null : _generate,
                    child: _generating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Generate month'),
                  ),
                ],
              ),
        floatingActionButton: widget.embedded
            ? FloatingActionButton.extended(
                onPressed: _generating ? null : _generate,
                backgroundColor: AppColors.accent,
                foregroundColor: const Color(0xFF1A1200),
                label: Text(_generating ? '…' : 'Generate month'),
              )
            : null,
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(invoicesProvider(widget.propertyId));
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
              if (list.isEmpty) {
                return ListView(
                  children: const [
                    SizedBox(height: 80),
                    Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No invoices yet. Assign tenants, then tap Generate month.\nM-Pesa STK comes later — record cash for now.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted, height: 1.5),
                      ),
                    ),
                  ],
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final inv = list[i];
                  return ScaleTransition(
                    scale: Tween(begin: 1.0, end: 1.03).animate(
                      CurvedAnimation(
                        parent: _successPulse,
                        curve: Curves.easeOutBack,
                      ),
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
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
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
                            '${monthLabel(inv.periodYear, inv.periodMonth)}\n'
                            '${formatKes(inv.amountPaidKes)} / ${formatKes(inv.amountKes)}',
                            style: const TextStyle(color: AppColors.muted),
                          ),
                          if (inv.status != InvoiceStatus.paid)
                            TextButton(
                              onPressed: () => _recordCash(inv),
                              child: const Text('Record cash'),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
