import 'package:property_manager/shared/models/enums.dart';

class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    required this.role,
    this.phone,
  });

  final String id;
  final String fullName;
  final AppRole role;
  final String? phone;

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id'] as String,
      fullName: (json['full_name'] as String?) ?? '',
      role: appRoleFromString((json['role'] as String?) ?? 'landlord'),
      phone: json['phone'] as String?,
    );
  }
}

class Property {
  const Property({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.floorsCount,
    this.address,
    this.county,
    this.town,
    this.paybill,
    this.tillNumber,
    this.unitsPerFloor = const {},
    this.unitCodeFormat = 'LETTER-###',
  });

  final String id;
  final String ownerId;
  final String name;
  final int floorsCount;
  final String? address;
  final String? county;
  final String? town;
  final String? paybill;
  final String? tillNumber;
  final Map<String, int> unitsPerFloor;
  final String unitCodeFormat;

  int capacityForFloor(int floor) => unitsPerFloor['$floor'] ?? 999;

  factory Property.fromJson(Map<String, dynamic> json) {
    Map<String, int> perFloor = {};
    final raw = json['units_per_floor'];
    if (raw is Map) {
      perFloor = raw.map(
        (k, v) => MapEntry(k.toString(), (v as num).toInt()),
      );
    }
    return Property(
      id: json['id'] as String,
      ownerId: json['owner_id'] as String,
      name: json['name'] as String,
      floorsCount: json['floors_count'] as int,
      address: json['address'] as String?,
      county: json['county'] as String?,
      town: json['town'] as String?,
      paybill: json['paybill'] as String?,
      tillNumber: json['till_number'] as String?,
      unitsPerFloor: perFloor,
      unitCodeFormat:
          (json['unit_code_format'] as String?) ?? 'LETTER-###',
    );
  }
}

class UnitType {
  const UnitType({
    required this.id,
    required this.propertyId,
    required this.name,
    required this.rentKes,
    this.depositMonths = 1,
    this.notes,
  });

  final String id;
  final String propertyId;
  final String name;
  final double rentKes;
  final double depositMonths;
  final String? notes;

  factory UnitType.fromJson(Map<String, dynamic> json) {
    return UnitType(
      id: json['id'] as String,
      propertyId: json['property_id'] as String,
      name: json['name'] as String,
      rentKes: (json['rent_kes'] as num).toDouble(),
      depositMonths: (json['deposit_months'] as num?)?.toDouble() ?? 1,
      notes: json['notes'] as String?,
    );
  }
}

class Unit {
  const Unit({
    required this.id,
    required this.propertyId,
    required this.unitTypeId,
    required this.code,
    required this.floor,
    required this.status,
    required this.condition,
    this.conditionNotes,
    this.lastInspectedAt,
    this.unitType,
    this.activeTenantName,
  });

  final String id;
  final String propertyId;
  final String unitTypeId;
  final String code;
  final int floor;
  final UnitStatus status;
  final UnitCondition condition;
  final String? conditionNotes;
  final DateTime? lastInspectedAt;
  final UnitType? unitType;
  final String? activeTenantName;

  double get rentKes => unitType?.rentKes ?? 0;

  factory Unit.fromJson(Map<String, dynamic> json) {
    UnitType? type;
    final rawType = json['unit_types'];
    if (rawType is Map<String, dynamic>) {
      type = UnitType.fromJson(rawType);
    }

    String? tenantName;
    final tenancies = json['tenancies'];
    if (tenancies is List && tenancies.isNotEmpty) {
      final first = tenancies.first;
      if (first is Map<String, dynamic>) {
        final tenants = first['tenants'];
        if (tenants is Map<String, dynamic>) {
          tenantName = tenants['full_name'] as String?;
        }
      }
    }

    return Unit(
      id: json['id'] as String,
      propertyId: json['property_id'] as String,
      unitTypeId: json['unit_type_id'] as String,
      code: json['code'] as String,
      floor: json['floor'] as int,
      status: unitStatusFromString((json['status'] as String?) ?? 'vacant'),
      condition:
          unitConditionFromString((json['condition'] as String?) ?? 'good'),
      conditionNotes: json['condition_notes'] as String?,
      lastInspectedAt: json['last_inspected_at'] != null
          ? DateTime.tryParse(json['last_inspected_at'] as String)
          : null,
      unitType: type,
      activeTenantName: tenantName,
    );
  }
}

class Tenant {
  const Tenant({
    required this.id,
    required this.propertyId,
    required this.fullName,
    required this.phone,
    this.userId,
    this.altPhone,
    this.nationalId,
    this.email,
    this.nextOfKinName,
    this.nextOfKinPhone,
  });

  final String id;
  final String propertyId;
  final String fullName;
  final String phone;
  final String? userId;
  final String? altPhone;
  final String? nationalId;
  final String? email;
  final String? nextOfKinName;
  final String? nextOfKinPhone;

  factory Tenant.fromJson(Map<String, dynamic> json) {
    return Tenant(
      id: json['id'] as String,
      propertyId: json['property_id'] as String,
      fullName: json['full_name'] as String,
      phone: json['phone'] as String,
      userId: json['user_id'] as String?,
      altPhone: json['alt_phone'] as String?,
      nationalId: json['national_id'] as String?,
      email: json['email'] as String?,
      nextOfKinName: json['next_of_kin_name'] as String?,
      nextOfKinPhone: json['next_of_kin_phone'] as String?,
    );
  }
}

class Tenancy {
  const Tenancy({
    required this.id,
    required this.unitId,
    required this.tenantId,
    required this.startDate,
    required this.isActive,
    required this.rentKesSnapshot,
    this.endDate,
    this.depositKes,
    this.depositPaid = false,
    this.tenant,
    this.unitCode,
  });

  final String id;
  final String unitId;
  final String tenantId;
  final DateTime startDate;
  final DateTime? endDate;
  final double? depositKes;
  final bool depositPaid;
  final bool isActive;
  final double rentKesSnapshot;
  final Tenant? tenant;
  final String? unitCode;

  factory Tenancy.fromJson(Map<String, dynamic> json) {
    Tenant? tenant;
    final rawTenant = json['tenants'];
    if (rawTenant is Map<String, dynamic>) {
      tenant = Tenant.fromJson(rawTenant);
    }
    String? unitCode;
    final rawUnit = json['units'];
    if (rawUnit is Map<String, dynamic>) {
      unitCode = rawUnit['code'] as String?;
    }

    return Tenancy(
      id: json['id'] as String,
      unitId: json['unit_id'] as String,
      tenantId: json['tenant_id'] as String,
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: json['end_date'] != null
          ? DateTime.tryParse(json['end_date'] as String)
          : null,
      depositKes: (json['deposit_kes'] as num?)?.toDouble(),
      depositPaid: (json['deposit_paid'] as bool?) ?? false,
      isActive: (json['is_active'] as bool?) ?? false,
      rentKesSnapshot: (json['rent_kes_snapshot'] as num).toDouble(),
      tenant: tenant,
      unitCode: unitCode,
    );
  }
}

class MaintenanceTicket {
  const MaintenanceTicket({
    required this.id,
    required this.propertyId,
    required this.unitId,
    required this.category,
    required this.title,
    required this.severity,
    required this.status,
    required this.blocksOccupancy,
    this.description,
    this.conditionReportId,
    this.tenancyId,
    this.unitCode,
    this.createdAt,
    this.accessNotes,
    this.urgencyNote,
  });

  final String id;
  final String propertyId;
  final String unitId;
  final String category;
  final String title;
  final String? description;
  final TicketSeverity severity;
  final TicketStatus status;
  final bool blocksOccupancy;
  final String? conditionReportId;
  final String? tenancyId;
  final String? unitCode;
  final DateTime? createdAt;
  final String? accessNotes;
  final String? urgencyNote;

  factory MaintenanceTicket.fromJson(Map<String, dynamic> json) {
    String? unitCode;
    final rawUnit = json['units'];
    if (rawUnit is Map<String, dynamic>) {
      unitCode = rawUnit['code'] as String?;
    }

    return MaintenanceTicket(
      id: json['id'] as String,
      propertyId: json['property_id'] as String,
      unitId: json['unit_id'] as String,
      category: json['category'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      severity:
          ticketSeverityFromString((json['severity'] as String?) ?? 'medium'),
      status: ticketStatusFromString((json['status'] as String?) ?? 'open'),
      blocksOccupancy: (json['blocks_occupancy'] as bool?) ?? false,
      conditionReportId: json['condition_report_id'] as String?,
      tenancyId: json['tenancy_id'] as String?,
      unitCode: unitCode,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      accessNotes: json['access_notes'] as String?,
      urgencyNote: json['urgency_note'] as String?,
    );
  }
}

class RentInvoice {
  const RentInvoice({
    required this.id,
    required this.tenancyId,
    required this.periodYear,
    required this.periodMonth,
    required this.amountKes,
    required this.amountPaidKes,
    required this.dueDate,
    required this.status,
    this.tenantName,
    this.unitCode,
  });

  final String id;
  final String tenancyId;
  final int periodYear;
  final int periodMonth;
  final double amountKes;
  final double amountPaidKes;
  final DateTime dueDate;
  final InvoiceStatus status;
  final String? tenantName;
  final String? unitCode;

  factory RentInvoice.fromJson(Map<String, dynamic> json) {
    String? tenantName;
    String? unitCode;
    final tenancy = json['tenancies'];
    if (tenancy is Map<String, dynamic>) {
      final tenants = tenancy['tenants'];
      if (tenants is Map<String, dynamic>) {
        tenantName = tenants['full_name'] as String?;
      }
      final units = tenancy['units'];
      if (units is Map<String, dynamic>) {
        unitCode = units['code'] as String?;
      }
    }

    return RentInvoice(
      id: json['id'] as String,
      tenancyId: json['tenancy_id'] as String,
      periodYear: json['period_year'] as int,
      periodMonth: json['period_month'] as int,
      amountKes: (json['amount_kes'] as num).toDouble(),
      amountPaidKes: (json['amount_paid_kes'] as num?)?.toDouble() ?? 0,
      dueDate: DateTime.parse(json['due_date'] as String),
      status: invoiceStatusFromString((json['status'] as String?) ?? 'pending'),
      tenantName: tenantName,
      unitCode: unitCode,
    );
  }
}
