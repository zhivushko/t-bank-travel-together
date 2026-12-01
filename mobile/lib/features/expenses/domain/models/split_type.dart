import '../../../../l10n/app_strings.dart';

enum SplitType {
  equal('EQUAL', AppStrings.splitEqual),
  exact('EXACT', AppStrings.splitExact);

  const SplitType(this.apiValue, this.label);

  final String apiValue;
  final String label;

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
