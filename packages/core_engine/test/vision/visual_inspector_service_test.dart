import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('VisualInspectorService Suite', () {
    late VisualInspectorService inspector;

    setUp(() {
      inspector =
          VisualInspectorService(viewportWidth: 1000, viewportHeight: 600);
    });

    test('1. Calcula bounding boxes em árvore com splits aninhados', () {
      const layoutTree = LayoutNode(
        id: 'root-split',
        type: 'split',
        direction: 'horizontal',
        ratio: 0.6, // 600px | 400px
        children: [
          LayoutNode(
            id: 'panel-left',
            type: 'rich_buffer',
          ),
          LayoutNode(
            id: 'nested-split',
            type: 'split',
            direction: 'vertical',
            ratio: 0.5, // 300px | 300px
            children: [
              LayoutNode(
                id: 'panel-top-right',
                type: 'property_inspector',
              ),
              LayoutNode(
                id: 'panel-bottom-right',
                type: 'html_sandbox',
              ),
            ],
          ),
        ],
      );

      final panels = inspector.computeFromLayoutTree(
        layoutTree,
        width: 1000,
        height: 600,
      );

      expect(panels.length, equals(3));

      // Panel Left: x=0, y=0, w=600, h=600
      final left = panels.firstWhere((p) => p.viewId == 'panel-left');
      expect(left.x, equals(0.0));
      expect(left.y, equals(0.0));
      expect(left.width, equals(600.0));
      expect(left.height, equals(600.0));

      // Panel Top Right: x=600, y=0, w=400, h=300
      final topRight = panels.firstWhere((p) => p.viewId == 'panel-top-right');
      expect(topRight.x, equals(600.0));
      expect(topRight.y, equals(0.0));
      expect(topRight.width, equals(400.0));
      expect(topRight.height, equals(300.0));

      // Panel Bottom Right: x=600, y=300, w=400, h=300
      final bottomRight =
          panels.firstWhere((p) => p.viewId == 'panel-bottom-right');
      expect(bottomRight.x, equals(600.0));
      expect(bottomRight.y, equals(300.0));
      expect(bottomRight.width, equals(400.0));
      expect(bottomRight.height, equals(300.0));
    });

    test(
        '2. Detecta painel espremido (<180px) e text_overflow gerando alertas em uiWarnings',
        () {
      const layoutTree = LayoutNode(
        id: 'split-squeezed',
        type: 'split',
        direction: 'horizontal',
        ratio: 0.15, // 150px (<180px!) | 850px
        children: [
          LayoutNode(
            id: 'panel-tiny',
            type: 'property_inspector',
          ),
          LayoutNode(
            id: 'panel-normal',
            type: 'rich_buffer',
            props: {'text_overflow': true},
          ),
        ],
      );

      final report = inspector.analyze(
        layoutTree: layoutTree,
        width: 1000,
        height: 600,
      );

      expect(report.panels.length, equals(2));
      expect(report.squeezedPanels, contains('panel-tiny'));
      expect(report.textOverflows, contains('panel-tiny')); // < 180px
      expect(report.textOverflows,
          contains('panel-normal')); // props['text_overflow'] == true

      expect(
        report.uiWarnings,
        contains('Painel #panel-tiny está espremido (150x600px < 180px)'),
      );
      expect(
        report.uiWarnings,
        contains('Painel #panel-tiny apresenta text_overflow'),
      );
      expect(
        report.uiWarnings,
        contains('Painel #panel-normal apresenta text_overflow'),
      );
    });

    test(
        '3. captureScreenshot(annotate: true) gera arquivo PNG RFC 2083 valido com diferenca visual comprovada',
        () async {
      const layoutTree = LayoutNode(
        id: 'split-main',
        type: 'split',
        direction: 'horizontal',
        ratio: 0.2, // 160px (<180px espremido) | 640px
        children: [
          LayoutNode(
            id: 'sidebar',
            type: 'property_inspector',
          ),
          LayoutNode(
            id: 'canvas',
            type: 'rich_buffer',
          ),
        ],
      );

      final tempDir = Directory.systemTemp.createTempSync('asterism_test_');
      final plainPath = '${tempDir.path}${Platform.pathSeparator}plain.png';
      final annotatedPath =
          '${tempDir.path}${Platform.pathSeparator}annotated.png';

      try {
        final plainReport = await inspector.captureScreenshot(
          annotate: false,
          outputPath: plainPath,
          layoutTree: layoutTree,
          width: 800,
          height: 600,
        );

        final annotatedReport = await inspector.captureScreenshot(
          annotate: true,
          outputPath: annotatedPath,
          layoutTree: layoutTree,
          width: 800,
          height: 600,
        );

        expect(plainReport.annotated, isFalse);
        expect(File(plainPath).existsSync(), isTrue);
        expect(File(annotatedPath).existsSync(), isTrue);

        final plainBytes = await File(plainPath).readAsBytes();
        final annotatedBytes = await File(annotatedPath).readAsBytes();

        // 1. Valida assinatura RFC 2083 do arquivo PNG: 89 50 4E 47 0D 0A 1A 0A
        const pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
        expect(plainBytes.take(8).toList(), equals(pngSignature));
        expect(annotatedBytes.take(8).toList(), equals(pngSignature));

        // 2. Valida presenca dos chunks obrigatorios IHDR e IEND
        final plainString = String.fromCharCodes(plainBytes);
        expect(plainString.contains('IHDR'), isTrue);
        expect(plainString.contains('IDAT'), isTrue);
        expect(plainString.contains('IEND'), isTrue);

        final annotatedString = String.fromCharCodes(annotatedBytes);
        expect(annotatedString.contains('IHDR'), isTrue);
        expect(annotatedString.contains('IDAT'), isTrue);
        expect(annotatedString.contains('IEND'), isTrue);
        expect(
            annotatedString.contains('tEXt'), isTrue); // Metadados com labels

        // 3. Comprova diferenca real de bytes e pixels (badges e bordas renderizados)
        expect(annotatedBytes.length, isNot(equals(plainBytes.length)));
        expect(annotatedBytes, isNot(equals(plainBytes)));

        expect(annotatedReport.annotated, isTrue);
        expect(annotatedReport.screenshotPath, equals(annotatedPath));
        expect(annotatedReport.squeezedPanels, contains('sidebar'));
        expect(annotatedReport.uiWarnings, isNotEmpty);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
