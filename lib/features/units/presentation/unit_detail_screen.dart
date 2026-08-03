import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class UnitDetailScreen extends ConsumerWidget {
  const UnitDetailScreen({
    super.key,
    required this.propertyId,
    required this.unitId,
  });

  final String propertyId;
  final String unitId;

  Color _statusColor(UnitStatus s) {
    switch (s) {
      case UnitStatus.vacant:
        return AppColors.accentGreen;
      case UnitStatus.occupied:
        return AppColors.accent;
      case UnitStatus.underMaintenance:
        return AppColors.danger;
      case UnitStatus.reserved:
        return AppColors.muted;
    }
  }

  Color _invoiceColor(InvoiceStatus s) {
    switch (s) {
      case InvoiceStatus.paid:
        return AppColors.accentGreen;
      case InvoiceStatus.partial:
        return AppColors.accent;
      case InvoiceStatus.overdue:
        return AppColors.danger;
      case InvoiceStatus.cancelled:
        return AppColors.muted;
      case InvoiceStatus.pending:
        return AppColors.muted;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(unitDetailProvider(unitId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Unit detail')),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(unitDetailProvider(unitId));
            await ref.read(unitDetailProvider(unitId).future);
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
            data: (d) => _body(context, ref, d),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, UnitDetail d) {
    final u = d.unit;
    final tenant = d.tenant;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        GlowCard(
          glowColor: _statusColor(u.status),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      u.code,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 26,
                      ),
                    ),
                  ),
                  StatusChip(
                    label: unitStatusToDb(u.status).replaceAll('_', ' '),
                    color: _statusColor(u.status),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _kv('Floor', '${u.floor}'),
              _kv('Type', u.unitType?.name ?? '—'),
              _kv('Monthly rent', formatKes(u.rentKes)),
              _kv('Condition',
                  unitConditionToDb(u.condition).replaceAll('_', ' ')),
              if ((u.conditionNotes ?? '').isNotEmpty)
                _kv('Notes', u.conditionNotes!),
            ],
          ),
        ),

        // Occupying tenant
        const SectionHeader(title: 'Occupying tenant'),
        if (tenant == null)
          GlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('This unit is vacant.',
                    style: TextStyle(color: AppColors.muted)),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => context.push(
                    '/properties/$propertyId/tenants/register?unitId=$unitId',
                  ),
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Register tenant'),
                ),
              ],
            ),
          )
        else
          GlowCard(
            glowColor: AppColors.accent,
            onTap: () => context.push(
              '/properties/$propertyId/tenants/${tenant.id}/detail',
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tenant.fullName,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: 6),
                _kv('Phone', tenant.phone),
                if (d.tenancy != null)
                  _kv('Since',
                      d.tenancy!.startDate.toIso8601String().split('T').first),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('View tenant →',
                      style: TextStyle(color: AppColors.accent)),
                ),
              ],
            ),
          ),

        // Rent snapshot
        const SectionHeader(title: 'Rent'),
        Row(
          children: [
            Expanded(
              child: _miniStat(
                'Rent paid',
                formatKes(d.rentPaidKes),
                AppColors.accentGreen,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _miniStat(
                'Rent due',
                formatKes(d.rentDueKes),
                d.rentDueKes > 0 ? AppColors.danger : AppColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Invoice history
        const SectionHeader(title: 'Invoice history'),
        if (d.invoices.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No invoices yet.',
                style: TextStyle(color: AppColors.muted)),
          )
        else
          ...d.invoices.map(
            (inv) => GlowCard(
              glowColor: _invoiceColor(inv.status),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          monthLabel(inv.periodYear, inv.periodMonth),
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatKes(inv.amountPaidKes)} of ${formatKes(inv.amountKes)}',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  StatusChip(
                    label: inv.status.name,
                    color: _invoiceColor(inv.status),
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 12),
        if (u.status == UnitStatus.occupied)
          OutlinedButton.icon(
            onPressed: () => context.push(
              '/properties/$propertyId/units/$unitId/move-out',
            ),
            icon: const Icon(Icons.logout),
            label: const Text('Move-out inspection'),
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
