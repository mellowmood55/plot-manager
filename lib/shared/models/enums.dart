enum AppRole { landlord, caretaker, tenant }

enum UnitStatus { vacant, occupied, underMaintenance, reserved }

enum UnitCondition { excellent, good, fair, poor, needsRepair }

enum TicketStatus { open, assigned, inProgress, done, verified, cancelled }

enum TicketSeverity { low, medium, high }

enum InspectionEvent { moveIn, moveOut, adhoc }

enum InvoiceStatus { pending, partial, paid, overdue, cancelled }

enum SubmissionStatus { pending, confirmed, rejected }

enum TicketScope { unit, common }

AppRole appRoleFromString(String value) {
  return AppRole.values.firstWhere(
    (e) => e.name == value || _snake(e.name) == value,
    orElse: () => AppRole.landlord,
  );
}

UnitStatus unitStatusFromString(String value) {
  switch (value) {
    case 'under_maintenance':
      return UnitStatus.underMaintenance;
    default:
      return UnitStatus.values.firstWhere(
        (e) => e.name == value,
        orElse: () => UnitStatus.vacant,
      );
  }
}

String unitStatusToDb(UnitStatus status) {
  switch (status) {
    case UnitStatus.underMaintenance:
      return 'under_maintenance';
    default:
      return status.name;
  }
}

UnitCondition unitConditionFromString(String value) {
  switch (value) {
    case 'needs_repair':
      return UnitCondition.needsRepair;
    default:
      return UnitCondition.values.firstWhere(
        (e) => e.name == value,
        orElse: () => UnitCondition.good,
      );
  }
}

String unitConditionToDb(UnitCondition c) {
  switch (c) {
    case UnitCondition.needsRepair:
      return 'needs_repair';
    default:
      return c.name;
  }
}

TicketStatus ticketStatusFromString(String value) {
  switch (value) {
    case 'in_progress':
      return TicketStatus.inProgress;
    case 'cancelled':
      return TicketStatus.cancelled;
    default:
      return TicketStatus.values.firstWhere(
        (e) => e.name == value,
        orElse: () => TicketStatus.open,
      );
  }
}

String ticketStatusToDb(TicketStatus s) {
  switch (s) {
    case TicketStatus.inProgress:
      return 'in_progress';
    default:
      return s.name;
  }
}

TicketSeverity ticketSeverityFromString(String value) {
  return TicketSeverity.values.firstWhere(
    (e) => e.name == value,
    orElse: () => TicketSeverity.medium,
  );
}

InspectionEvent inspectionEventFromString(String value) {
  switch (value) {
    case 'move_in':
      return InspectionEvent.moveIn;
    case 'move_out':
      return InspectionEvent.moveOut;
    default:
      return InspectionEvent.adhoc;
  }
}

String inspectionEventToDb(InspectionEvent e) {
  switch (e) {
    case InspectionEvent.moveIn:
      return 'move_in';
    case InspectionEvent.moveOut:
      return 'move_out';
    case InspectionEvent.adhoc:
      return 'adhoc';
  }
}

InvoiceStatus invoiceStatusFromString(String value) {
  return InvoiceStatus.values.firstWhere(
    (e) => e.name == value,
    orElse: () => InvoiceStatus.pending,
  );
}

SubmissionStatus submissionStatusFromString(String value) {
  return SubmissionStatus.values.firstWhere(
    (e) => e.name == value,
    orElse: () => SubmissionStatus.pending,
  );
}

TicketScope ticketScopeFromString(String value) {
  return TicketScope.values.firstWhere(
    (e) => e.name == value,
    orElse: () => TicketScope.unit,
  );
}

String _snake(String camel) {
  return camel.replaceAllMapped(
    RegExp(r'[A-Z]'),
    (m) => '_${m.group(0)!.toLowerCase()}',
  );
}

String labelize(String raw) {
  return raw
      .replaceAll('_', ' ')
      .split(RegExp(r'(?=[A-Z])|\s+'))
      .where((s) => s.isNotEmpty)
      .map((s) => '${s[0].toUpperCase()}${s.substring(1)}')
      .join(' ');
}
