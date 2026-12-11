/// The order plays are ranked in everywhere: most plays first, then by name.
int byPlaysThenName(int aPlays, String aName, int bPlays, String bName) {
  final byPlays = bPlays.compareTo(aPlays);
  return byPlays != 0 ? byPlays : aName.compareTo(bName);
}
