import 'package:cli_protocol/cli_protocol.dart';
import 'package:test/test.dart';

void main() {
  group('CommandEnvelope', () {
    test('creates success envelope with default values', () {
      final envelope = CommandEnvelope.success(
        command: 'nodes.create',
        data: {'id': 'node-1', 'title': 'Test Node'},
      );

      expect(envelope.ok, isTrue);
      expect(envelope.error, isNull);
      expect(envelope.command, equals('nodes.create'));
      expect(envelope.data, equals({'id': 'node-1', 'title': 'Test Node'}));
      expect(envelope.affectedIds, isEmpty);
      expect(envelope.uiWarnings, isEmpty);
      expect(envelope.eventId, isNull);
    });

    test('creates failure envelope with required error message', () {
      final envelope = CommandEnvelope.failure(
        'Node not found',
        command: 'nodes.get',
        uiWarnings: ['Deprecated query field used'],
      );

      expect(envelope.ok, isFalse);
      expect(envelope.error, equals('Node not found'));
      expect(envelope.command, equals('nodes.get'));
      expect(envelope.uiWarnings, equals(['Deprecated query field used']));
      expect(envelope.data, isEmpty);
      expect(envelope.affectedIds, isEmpty);
    });

    test('serializes to json with snake_case protocol keys', () {
      const envelope = CommandEnvelope(
        ok: true,
        eventId: 'evt-100',
        command: 'edges.link',
        affectedIds: ['node-1', 'node-2'],
        data: {'weight': 1.5},
        uiWarnings: ['Low contrast'],
        error: null,
      );

      final json = envelope.toJson();

      expect(json['ok'], isTrue);
      expect(json['event_id'], equals('evt-100'));
      expect(json['command'], equals('edges.link'));
      expect(json['affected_ids'], equals(['node-1', 'node-2']));
      expect(json['data'], equals({'weight': 1.5}));
      expect(json['ui_warnings'], equals(['Low contrast']));
      expect(json['error'], isNull);
    });

    test('deserializes from json correctly', () {
      final json = <String, dynamic>{
        'ok': true,
        'event_id': 'evt-200',
        'command': 'views.patch',
        'affected_ids': ['view-1'],
        'data': {'ratio': 0.7},
        'ui_warnings': <dynamic>[],
        'error': null,
      };

      final envelope = CommandEnvelope.fromJson(json);

      expect(envelope.ok, isTrue);
      expect(envelope.eventId, equals('evt-200'));
      expect(envelope.command, equals('views.patch'));
      expect(envelope.affectedIds, equals(['view-1']));
      expect(envelope.data, equals({'ratio': 0.7}));
      expect(envelope.uiWarnings, isEmpty);
      expect(envelope.error, isNull);
    });

    test('deserializes minimal failure json with null and missing fields', () {
      final json = <String, dynamic>{
        'ok': false,
        'error': 'Syntax error in ACP command',
      };

      final envelope = CommandEnvelope.fromJson(json);

      expect(envelope.ok, isFalse);
      expect(envelope.error, equals('Syntax error in ACP command'));
      expect(envelope.eventId, isNull);
      expect(envelope.command, isNull);
      expect(envelope.affectedIds, isEmpty);
      expect(envelope.data, isEmpty);
      expect(envelope.uiWarnings, isEmpty);
    });
  });
}
