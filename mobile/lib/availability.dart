DateTime istanbulToday([DateTime? now]) {
  final local = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 3));
  return DateTime(local.year, local.month, local.day);
}

class UnavailablePeriod {
  const UnavailablePeriod(this.start, this.end);
  final DateTime start;
  final DateTime end;
  bool overlaps(DateTime from, DateTime to) =>
      !start.isAfter(to) && !end.isBefore(from);
}

bool canBookDates(DateTime from, DateTime to, List<UnavailablePeriod> blocked,
        {DateTime? today}) =>
    !from.isBefore(today ?? istanbulToday()) &&
    !to.isBefore(from) &&
    !blocked.any((p) => p.overlaps(from, to));

DateTime nextAvailableDay(List<UnavailablePeriod> blocked, {DateTime? today}) {
  var candidate = today ?? istanbulToday();
  final sorted = [...blocked]..sort((a, b) => a.start.compareTo(b.start));
  for (final period in sorted) {
    if (period.overlaps(candidate, candidate)) {
      candidate = period.end.add(const Duration(days: 1));
    }
  }
  return candidate;
}
