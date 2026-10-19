import 'package:cli_protocol/cli_protocol.dart';
import 'package:test/test.dart';

void main() {
  group('PanelTelemetry & TelemetryReport Suite', () {
    test('PanelTelemetry calculates isSqueezed and badgeLabel correctly', () {
      const normalPanel = PanelTelemetry(
        viewId: 'panel-editor',
        primitiveType: 'rich_buffer',
        x: 0,
        y: 0,
        width: 800.4,
        height: 600.2,
      );

      expect(normalPanel.isSqueezed, isFalse);
      expect(normalPanel.badgeLabel, equals('[#panel-editor | 800x600]'));

      const narrowPanel = PanelTelemetry(
        viewId: 'panel-sidebar',
        primitiveType: 'property_inspector',
        x: 800,
        y: 0,
        width: 179.9,
        height: 600,
      );
      expect(narrowPanel.isSqueezed, isTrue);

      const shortPanel = PanelTelemetry(
        viewId: 'panel-bottom',
        primitiveType: 'html_sandbox',
        x: 0,
        y: 500,
        width: 400,
        height: 120,
        hasTextOverflow: true,
      );
      expect(shortPanel.isSqueezed, isTrue);
      expect(shortPanel.hasTextOverflow, isTrue);
    });

    test('PanelTelemetry serializes and deserializes cleanly', () {
      const original = PanelTelemetry(
        viewId: 'panel-1',
        primitiveType: 'rich_buffer',
        x: 10.5,
        y: 20.0,
        width: 320.0,
        height: 240.0,
        hasTextOverflow: true,
      );

      final json = original.toJson();
      expect(json['view_id'], equals('panel-1'));
      expect(json['primitive_type'], equals('rich_buffer'));
      expect(json['x'], equals(10.5));
      expect(json['y'], equals(20.0));
      expect(json['width'], equals(320.0));
      expect(json['height'], equals(240.0));
      expect(json['is_squeezed'], isFalse);
      expect(json['has_text_overflow'], isTrue);
      expect(json['badge_label'], equals('[#panel-1 | 320x240]'));

      final fromJson = PanelTelemetry.fromJson(json);
      expect(fromJson, equals(original));
    });

    test('TelemetryReport serializes and deserializes completely', () {
      const panel1 = PanelTelemetry(
        viewId: 'p1',
        primitiveType: 'rich_buffer',
        x: 0,
        y: 0,
        width: 1200,
        height: 900,
      );
      const panel2 = PanelTelemetry(
        viewId: 'p2',
        primitiveType: 'html_sandbox',
        x: 1200,
        y: 0,
        width: 150,
        height: 900,
      );

      const report = TelemetryReport(
        viewportWidth: 1440,
        viewportHeight: 900,
        annotated: true,
        screenshotPath: '/tmp/screenshot.png',
        panels: [panel1, panel2],
        squeezedPanels: ['p2'],
        textOverflows: [],
        uiWarnings: ['Painel #p2 está espremido (150x900px < 180px)'],
      );

      final json = report.toJson();
      expect(json['viewport_width'], equals(1440.0));
      expect(json['viewport_height'], equals(900.0));
      expect(json['annotated'], isTrue);
      expect(json['screenshot_path'], equals('/tmp/screenshot.png'));
      expect((json['panels'] as List).length, equals(2));
      expect(json['squeezed_panels'], equals(['p2']));
      expect(json['ui_warnings'],
          contains('Painel #p2 está espremido (150x900px < 180px)'));

      final restored = TelemetryReport.fromJson(json);
      expect(restored.viewportWidth, equals(1440.0));
      expect(restored.viewportHeight, equals(900.0));
      expect(restored.annotated, isTrue);
      expect(restored.screenshotPath, equals('/tmp/screenshot.png'));
      expect(restored.panels.length, equals(2));
      expect(restored.panels.first.viewId, equals('p1'));
      expect(restored.squeezedPanels, equals(['p2']));
      expect(restored.uiWarnings, equals(report.uiWarnings));
    });
  });
}
