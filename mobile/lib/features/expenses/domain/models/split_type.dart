/// Strategy used to divide an expense among trip participants.
enum SplitType {
  equal('EQUAL', 'Поровну'),
  exact('EXACT', 'Точные суммы');

  const SplitType(this.apiValue, this.label);

  /// Backend wire identifier.
  final String apiValue;

  /// Human-readable Russian label shown in the segmented control.
  final String label;

  /// Parses a [SplitType] from a backend string, defaulting to [equal].
  static SplitType fromApi(String? value) {
    if (value == null) return SplitType.equal;
    final normalized = value.trim().toUpperCase();
    for (final type in SplitType.values) {
      if (type.apiValue == normalized) {
        return type;
      }
    }
    return SplitType.equal;
  }
}
