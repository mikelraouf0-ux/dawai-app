import 'package:flutter_test/flutter_test.dart';
import 'package:dawai_app/models/medication.dart';

void main() {
  test('computeIntervalTimes generates sorted 8h schedule', () {
    final times = computeIntervalTimes('08:00', 8);
    expect(times, ['00:00', '08:00', '16:00']);
  });
}
