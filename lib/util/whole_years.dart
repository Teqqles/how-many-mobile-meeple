/// Whole years from [from] to [to], floored; 0 if less than a year, or if
/// [from] is the later.
int wholeYears(DateTime from, DateTime to) {
  var years = to.year - from.year;
  if (to.month < from.month || (to.month == from.month && to.day < from.day)) {
    years--;
  }
  return years < 0 ? 0 : years;
}
