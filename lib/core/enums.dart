T _parseEnum<T extends Enum>(List<T> values, String raw, String what) {
  for (final v in values) {
    if (v.name == raw) return v;
  }
  throw FormatException('Invalid $what: $raw');
}

enum TxType {
  income,
  expense;

  static TxType parse(String raw) => _parseEnum(TxType.values, raw, 'transaction type');
  bool get isIncome => this == TxType.income;
}

enum Frequency {
  daily,
  weekly,
  monthly,
  yearly;

  static Frequency parse(String raw) => _parseEnum(Frequency.values, raw, 'frequency');
}

enum ScheduleStatus {
  active,
  paused,
  cancelled;

  static ScheduleStatus parse(String raw) => _parseEnum(ScheduleStatus.values, raw, 'schedule status');
}

enum HistoryAction {
  created,
  updated,
  deleted,
  restored,
  permanentlyDeleted,
  generated;

  static HistoryAction parse(String raw) => _parseEnum(HistoryAction.values, raw, 'history action');
}
