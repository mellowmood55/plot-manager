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
    this.rentReminderDay = 5,
    this.allowSettledSubmissions = false,
    this.allowPartialPromises = true,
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
  final int rentReminderDay;
  final bool allowSettledSubmissions;
  final bool allowPartialPromises;

  int capacityForFloor(int floor) => unitsPerFloor['$floor'] ?? 999;

  /// Sum of units-per-floor slots for floors 0..floorsCount.
  int get totalCapacity {
    var sum = 0;
    for (var f = 0; f <= floorsCount; f++) {
      sum += capacityForFloor(f);
    }
    return sum;
  }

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
      rentReminderDay: (json['rent_reminder_day'] as num?)?.toInt() ?? 5,
      allowSettledSubmissions:
          (json['allow_settled_submissions'] as bool?) ?? false,
      allowPartialPromises:
          (json['allow_partial_promises'] as bool?) ?? true,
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
    required this.category,
    required this.title,
    required this.severity,
    required this.status,
    required this.blocksOccupancy,
    this.scope = TicketScope.unit,
    this.unitId,
    this.description,
    this.conditionReportId,
    this.tenancyId,
    this.unitCode,
    this.createdAt,
    this.accessNotes,
    this.urgencyNote,
    this.contractorId,
    this.contractorName,
    this.contractorPhone,
    this.scheduledAt,
    this.startedAt,
    this.costEstimateKes,
    this.costActualKes,
    this.completionNotes,
    this.rating,
    this.verificationFeedback,
  });

  final String id;
  final String propertyId;
  final TicketScope scope;
  final String? unitId;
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
  final String? contractorId;
  final String? contractorName;
  final String? contractorPhone;
  final DateTime? scheduledAt;
  final DateTime? startedAt;
  final double? costEstimateKes;
  final double? costActualKes;
  final String? completionNotes;
  final int? rating;
  final String? verificationFeedback;

  bool get isCommon => scope == TicketScope.common;

  /// Human-friendly location label for lists and detail screens.
  String get locationLabel =>
      isCommon ? 'Common area' : (unitCode ?? 'Unit');

  bool get isTerminal =>
      status == TicketStatus.verified || status == TicketStatus.cancelled;

  factory MaintenanceTicket.fromJson(Map<String, dynamic> json) {
    String? unitCode;
    final rawUnit = json['units'];
    if (rawUnit is Map<String, dynamic>) {
      unitCode = rawUnit['code'] as String?;
    }

    String? contractorName;
    String? contractorPhone;
    final rawContractor = json['contractors'];
    if (rawContractor is Map<String, dynamic>) {
      contractorName = rawContractor['name'] as String?;
      contractorPhone = rawContractor['phone'] as String?;
    }

    return MaintenanceTicket(
      id: json['id'] as String,
      propertyId: json['property_id'] as String,
      scope: ticketScopeFromString((json['scope'] as String?) ?? 'unit'),
      unitId: json['unit_id'] as String?,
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
      contractorId: json['contractor_id'] as String?,
      contractorName: contractorName,
      contractorPhone: contractorPhone,
      scheduledAt: json['scheduled_at'] != null
          ? DateTime.tryParse(json['scheduled_at'] as String)
          : null,
      startedAt: json['started_at'] != null
          ? DateTime.tryParse(json['started_at'] as String)
          : null,
      costEstimateKes: (json['cost_estimate_kes'] as num?)?.toDouble(),
      costActualKes: (json['cost_actual_kes'] as num?)?.toDouble(),
      completionNotes: json['completion_notes'] as String?,
      rating: (json['rating'] as num?)?.toInt(),
      verificationFeedback: json['verification_feedback'] as String?,
    );
  }
}

class Contractor {
  const Contractor({
    required this.id,
    required this.name,
    required this.phone,
    this.skills = const [],
    this.createdAt,
  });

  final String id;
  final String name;
  final String phone;
  final List<String> skills;
  final DateTime? createdAt;

  factory Contractor.fromJson(Map<String, dynamic> json) {
    final rawSkills = json['skills'];
    final skills = <String>[];
    if (rawSkills is List) {
      for (final s in rawSkills) {
        if (s != null) skills.add(s.toString());
      }
    }
    return Contractor(
      id: json['id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String,
      skills: skills,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}

class TicketStatusHistoryEntry {
  const TicketStatusHistoryEntry({
    required this.id,
    required this.ticketId,
    required this.newStatus,
    required this.createdAt,
    this.previousStatus,
    this.changedBy,
    this.changedByName,
    this.notes,
  });

  final String id;
  final String ticketId;
  final TicketStatus? previousStatus;
  final TicketStatus newStatus;
  final String? changedBy;
  final String? changedByName;
  final String? notes;
  final DateTime createdAt;

  factory TicketStatusHistoryEntry.fromJson(Map<String, dynamic> json) {
    String? changedByName;
    final profile = json['profiles'];
    if (profile is Map<String, dynamic>) {
      changedByName = profile['full_name'] as String?;
    }
    return TicketStatusHistoryEntry(
      id: json['id'] as String,
      ticketId: json['ticket_id'] as String,
      previousStatus: json['previous_status'] != null
          ? ticketStatusFromString(json['previous_status'] as String)
          : null,
      newStatus: ticketStatusFromString(
        (json['new_status'] as String?) ?? 'open',
      ),
      changedBy: json['changed_by'] as String?,
      changedByName: changedByName,
      notes: json['notes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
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
    this.balanceDueOn,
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
  final DateTime? balanceDueOn;

  double get balanceKes {
    final b = amountKes - amountPaidKes;
    return b < 0 ? 0 : b;
  }

  bool get isSettled =>
      status == InvoiceStatus.paid || status == InvoiceStatus.cancelled;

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
      balanceDueOn: json['balance_due_on'] != null
          ? DateTime.tryParse(json['balance_due_on'] as String)
          : null,
    );
  }
}

class Payment {
  const Payment({
    required this.id,
    required this.invoiceId,
    required this.amountKes,
    required this.method,
    required this.paidAt,
    this.mpesaReceipt,
  });

  final String id;
  final String invoiceId;
  final double amountKes;
  final String method;
  final DateTime paidAt;
  final String? mpesaReceipt;

  factory Payment.fromJson(Map<String, dynamic> json) {
    return Payment(
      id: json['id'] as String,
      invoiceId: json['invoice_id'] as String,
      amountKes: (json['amount_kes'] as num).toDouble(),
      method: (json['method'] as String?) ?? 'cash',
      paidAt: DateTime.parse(json['paid_at'] as String),
      mpesaReceipt: json['mpesa_receipt'] as String?,
    );
  }
}

class PaymentSubmission {
  const PaymentSubmission({
    required this.id,
    required this.tenancyId,
    required this.status,
    required this.createdAt,
    this.submittedBy,
    this.rawMessage,
    this.parsedAmountKes,
    this.parsedReceipt,
    this.note,
    this.resolvedAt,
    this.tenantName,
    this.unitCode,
    this.promisedBalanceDueOn,
  });

  final String id;
  final String tenancyId;
  final SubmissionStatus status;
  final DateTime createdAt;
  final String? submittedBy;
  final String? rawMessage;
  final double? parsedAmountKes;
  final String? parsedReceipt;
  final String? note;
  final DateTime? resolvedAt;
  final String? tenantName;
  final String? unitCode;
  final DateTime? promisedBalanceDueOn;

  factory PaymentSubmission.fromJson(Map<String, dynamic> json) {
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

    return PaymentSubmission(
      id: json['id'] as String,
      tenancyId: json['tenancy_id'] as String,
      status: submissionStatusFromString(
        (json['status'] as String?) ?? 'pending',
      ),
      createdAt: DateTime.parse(json['created_at'] as String),
      submittedBy: json['submitted_by'] as String?,
      rawMessage: json['raw_message'] as String?,
      parsedAmountKes: (json['parsed_amount_kes'] as num?)?.toDouble(),
      parsedReceipt: json['parsed_receipt'] as String?,
      note: json['note'] as String?,
      resolvedAt: json['resolved_at'] != null
          ? DateTime.tryParse(json['resolved_at'] as String)
          : null,
      tenantName: tenantName,
      unitCode: unitCode,
      promisedBalanceDueOn: json['promised_balance_due_on'] != null
          ? DateTime.tryParse(json['promised_balance_due_on'] as String)
          : null,
    );
  }
}

class Announcement {
  const Announcement({
    required this.id,
    required this.propertyId,
    required this.title,
    required this.createdAt,
    this.body,
    this.createdBy,
  });

  final String id;
  final String propertyId;
  final String title;
  final DateTime createdAt;
  final String? body;
  final String? createdBy;

  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      id: json['id'] as String,
      propertyId: json['property_id'] as String,
      title: json['title'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      body: json['body'] as String?,
      createdBy: json['created_by'] as String?,
    );
  }
}
