import 'package:community_app/tenant/module_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Fields', () {
    final f = Fields({'Amount_Due': '₹1,250.50', 'Count': '7', 'Flag': 'Yes', 'Name': '  Tower ', 'Nothing': null, 'Blank': ' ', 'Word': 'null', 'When': '2026-03-01 10:30:00', 'Zero': '0000-00-00', 'Inner': {'A': 1}, 'Rows': [{'x': 1}, 'junk', null]});
    test('names ignore case and underscores; text, numbers, flags and dates read from either form', () {
      expect(f.number('amountdue'), 1250.5);
      expect(f.integer('COUNT'), 7);
      expect(f.flag('flag'), isTrue);
      expect(f.str('name'), 'Tower');
      expect((f.str('nothing'), f.str('blank'), f.str('word'), f.str('inner'), f.str('missing')), (null, null, null, null, null));
      expect(f.when('when'), DateTime(2026, 3, 1, 10, 30));
      expect(f.when('zero'), isNull);
      expect(f.date('when'), '01 Mar 2026');
      expect(f.date('name'), 'Tower'); // not a date: as it is
      expect(f.map('inner')!.integer('a'), 1);
      expect(f.rows('rows').length, 1);
      expect(f.rows('missing'), isEmpty);
      expect(f.any(['nothing', 'missing', 'name']), 'Tower');
    });
  });

  group('answerData', () {
    test('the data of an answer; a refusal, no data or no JSON throws', () {
      expect(answerFields('{"status":true,"data":{"a":"b"}}').str('a'), 'b');
      for (final bad in [null, 'nope', 5, {'status': false, 'data': {}}, {'status': 'false', 'data': {}}, {'status': true}, {'status': true, 'data': 3}]) {
        expect(() => answerFields(bad), throwsA(anything), reason: '$bad');
      }
      expect(answerData({'data': [1]}), [1]);
    });
  });
}
