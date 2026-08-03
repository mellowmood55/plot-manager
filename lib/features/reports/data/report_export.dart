import 'dart:io';

import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:share_plus/share_plus.dart';

class ReportExportPayload {
  const ReportExportPayload({
    required this.propertyName,
    required this.units,
    required this.tenants,
    required this.tickets,
    required this.invoices,
    required this.revenue,
    required this.occupancyPct,
    required this.openTickets,
    required this.overdueInvoices,
  });

  final String propertyName;
  final List<Unit> units;
  final List<Tenant> tenants;
  final List<MaintenanceTicket> tickets;
  final List<RentInvoice> invoices;
  final RevenueSummary revenue;
  final int occupancyPct;
  final int openTickets;
  final int overdueInvoices;
}

class ReportExporter {
  static Future<void> shareCsv(ReportExportPayload data) async {
    final rows = <List<dynamic>>[
      ['Property', data.propertyName],
      ['Exported at', DateTime.now().toIso8601String()],
      ['Collected', data.revenue.collectedKes],
      ['Billed', data.revenue.billedKes],
      ['Outstanding', data.revenue.outstandingKes],
      ['Occupancy %', data.occupancyPct],
      ['Open tickets', data.openTickets],
      ['Overdue invoices', data.overdueInvoices],
      [],
      ['UNITS'],
      ['Code', 'Floor', 'Type', 'Status', 'Condition', 'Tenant', 'Rent'],
      ...data.units.map((u) => [
            u.code,
            u.floor,
            u.unitType?.name ?? '',
            unitStatusToDb(u.status),
            unitConditionToDb(u.condition),
            u.activeTenantName ?? '',
            u.rentKes,
          ]),
      [],
      ['TENANTS'],
      ['Name', 'Phone', 'Email', 'National ID'],
      ...data.tenants.map((t) => [
            t.fullName,
            t.phone,
            t.email ?? '',
            t.nationalId ?? '',
          ]),
      [],
      ['TICKETS'],
      ['Title', 'Location', 'Category', 'Severity', 'Status'],
      ...data.tickets.map((t) => [
            t.title,
            t.locationLabel,
            t.category,
            t.severity.name,
            ticketStatusToDb(t.status),
          ]),
      [],
      ['INVOICES'],
      [
        'Period',
        'Unit',
        'Tenant',
        'Amount',
        'Paid',
        'Balance',
        'Status',
        'Due date'
      ],
      ...data.invoices.map((i) => [
            '${i.periodYear}-${i.periodMonth.toString().padLeft(2, '0')}',
            i.unitCode ?? '',
            i.tenantName ?? '',
            i.amountKes,
            i.amountPaidKes,
            i.balanceKes,
            i.status.name,
            i.dueDate.toIso8601String().split('T').first,
          ]),
    ];

    final csvText = csv.encode(rows);
    final dir = await getTemporaryDirectory();
    final safeName = data.propertyName.replaceAll(RegExp(r'[^\w\-]+'), '_');
    final file = File(
      '${dir.path}/report_${safeName}_${DateTime.now().millisecondsSinceEpoch}.csv',
    );
    await file.writeAsString(csvText);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: 'Report — ${data.propertyName}',
        text: 'Property report (CSV) for ${data.propertyName}',
      ),
    );
  }

  static Future<void> sharePdf(ReportExportPayload data) async {
    final doc = pw.Document();
    final when = DateTime.now().toIso8601String().split('T').first;

    pw.Widget sectionTitle(String t) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
          child: pw.Text(t,
              style:
                  pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Text(
            data.propertyName,
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text('Property report · $when',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          pw.SizedBox(height: 12),
          pw.Text(
            'Collected ${formatKes(data.revenue.collectedKes)} · '
            'Billed ${formatKes(data.revenue.billedKes)} · '
            'Outstanding ${formatKes(data.revenue.outstandingKes)}',
          ),
          pw.Text(
            'Occupancy ${data.occupancyPct}% · Open tickets ${data.openTickets} · '
            'Overdue ${data.overdueInvoices}',
          ),
          sectionTitle('Units'),
          pw.TableHelper.fromTextArray(
            headers: const ['Code', 'Floor', 'Type', 'Status', 'Rent'],
            data: data.units
                .map((u) => [
                      u.code,
                      '${u.floor}',
                      u.unitType?.name ?? '',
                      unitStatusToDb(u.status),
                      formatKes(u.rentKes),
                    ])
                .toList(),
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignment: pw.Alignment.centerLeft,
          ),
          sectionTitle('Tenants'),
          pw.TableHelper.fromTextArray(
            headers: const ['Name', 'Phone', 'Email'],
            data: data.tenants
                .map((t) => [t.fullName, t.phone, t.email ?? ''])
                .toList(),
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignment: pw.Alignment.centerLeft,
          ),
          sectionTitle('Tickets'),
          pw.TableHelper.fromTextArray(
            headers: const ['Title', 'Location', 'Status'],
            data: data.tickets
                .map((t) => [
                      t.title,
                      t.locationLabel,
                      ticketStatusToDb(t.status),
                    ])
                .toList(),
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignment: pw.Alignment.centerLeft,
          ),
          sectionTitle('Invoices'),
          pw.TableHelper.fromTextArray(
            headers: const ['Period', 'Unit', 'Amount', 'Paid', 'Status'],
            data: data.invoices
                .map((i) => [
                      '${i.periodYear}-${i.periodMonth.toString().padLeft(2, '0')}',
                      i.unitCode ?? '',
                      formatKes(i.amountKes),
                      formatKes(i.amountPaidKes),
                      i.status.name,
                    ])
                .toList(),
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignment: pw.Alignment.centerLeft,
          ),
        ],
      ),
    );

    final bytes = await doc.save();
    final dir = await getTemporaryDirectory();
    final safeName = data.propertyName.replaceAll(RegExp(r'[^\w\-]+'), '_');
    final file = File(
      '${dir.path}/report_${safeName}_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: 'Report — ${data.propertyName}',
        text: 'Property report (PDF) for ${data.propertyName}',
      ),
    );
  }
}
