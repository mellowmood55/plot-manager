import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class TenantDetailScreen extends ConsumerWidget {
  const TenantDetailScreen({
    super.key,
    required this.propertyId,
    required this.tenantId,
  });

  final String propertyId;
  final String tenantId;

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
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(tenantDetailProvider(tenantId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Tenant detail')),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(tenantDetailProvider(tenantId));
            await ref.read(tenantDetailProvider(tenantId).future);
          },
          child: detailAsync.when(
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
            data: (d) => _body(context, d),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, TenantDetail d) {
    final t = d.tenant;
    final ty = d.tenancy;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        GlowCard(
          glowColor: AppColors.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.fullName,
                style:
                    TextStyle(fontWeight: FontWeight.w800, fontSize: 24),
              ),
              const SizedBox(height: 10),
              _kv('Phone', t.phone),
              if ((t.altPhone ?? '').isNotEmpty) _kv('Alt phone', t.altPhone!),
              if ((t.email ?? '').isNotEmpty) _kv('Email', t.email!),
              if ((t.nationalId ?? '').isNotEmpty)
                _kv('National ID', t.nationalId!),
              if ((t.nextOfKinName ?? '').isNotEmpty)
                _kv('Next of kin', t.nextOfKinName!),
              if ((t.nextOfKinPhone ?? '').isNotEmpty)
                _kv('Kin phone', t.nextOfKinPhone!),
            ],
          ),
        ),

        const SectionHeader(title: 'Current unit'),
        if (ty == null)
          GlowCard(
            child: Text('No active tenancy.',
                style: TextStyle(color: AppColors.muted)),
          )
        else
          GlowCard(
            glowColor: AppColors.accentGreen,
            onTap: () => context.push(
              '/properties/$propertyId/units/${ty.unitId}/detail',
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unit ${ty.unitCode ?? '—'}',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: 6),
                _kv('Monthly rent', formatKes(ty.rentKesSnapshot)),
                _kv('Since',
                    ty.startDate.toIso8601String().split('T').first),
                if (ty.depositKes != null)
                  _kv('Deposit',
                      '${formatKes(ty.depositKes!)} · ${ty.depositPaid ? 'paid' : 'unpaid'}'),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('View unit →',
                      style: TextStyle(color: AppColors.accentGreen)),
                ),
              ],
            ),
          ),

        const SectionHeader(title: 'Rent'),
        Row(
          children: [
            Expanded(
              child: _miniStat(
                'Paid',
                formatKes(d.rentPaidKes),
                AppColors.accentGreen,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _miniStat(
                'Due',
                formatKes(d.rentDueKes),
                d.rentDueKes > 0 ? AppColors.danger : AppColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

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

        const SectionHeader(title: 'Maintenance tickets'),
        if (d.tickets.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No tickets on their unit.',
                style: TextStyle(color: AppColors.muted)),
          )
        else
          ...d.tickets.map(
            (tk) => GlowCard(
              glowColor: _ticketColor(tk.status),
              onTap: () => context.push(
                '/properties/$propertyId/maintenance/${tk.id}/detail',
              ),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tk.title,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  StatusChip(
                    label: ticketStatusToDb(tk.status).replaceAll('_', ' '),
                    color: _ticketColor(tk.status),
                  ),
                ],
              ),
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
