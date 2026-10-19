import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cli_protocol/cli_protocol.dart';
import '../models/node_entity.dart';

/// Serviço responsável por inspecionar a árvore de layout, calcular coordenadas reais,
/// detectar problemas de usabilidade (painéis espremidos e overflow) e renderizar
/// capturas visuais em formato PNG RFC 2083 em puro Dart com suporte a anotações.
class VisualInspectorService {
  final Map<String, PanelTelemetry> _registeredPanels = {};

  double viewportWidth;
  double viewportHeight;

  VisualInspectorService({
    this.viewportWidth = 1440.0,
    this.viewportHeight = 900.0,
  });

  /// Registra ou atualiza a telemetria de um painel montado pela UI.
  void registerPanel(PanelTelemetry telemetry) {
    _registeredPanels[telemetry.viewId] = telemetry;
  }

  /// Remove o registro de um painel quando desmontado da UI.
  void unregisterPanel(String viewId) {
    _registeredPanels.remove(viewId);
  }

  /// Limpa todos os painéis registrados pela UI.
  void clearRegisteredPanels() {
    _registeredPanels.clear();
  }

  /// Retorna uma cópia imutável dos painéis registrados dinamicamente.
  Map<String, PanelTelemetry> get registeredPanels =>
      Map.unmodifiable(_registeredPanels);

  /// Calcula as coordenadas das caixas delimitadoras de cada painel a partir
  /// da árvore hierárquica [LayoutNode], respeitando splits, proporções e abas.
  List<PanelTelemetry> computeFromLayoutTree(
    LayoutNode root, {
    double x = 0,
    double y = 0,
    double width = 1440.0,
    double height = 900.0,
    double? totalViewportWidth,
    Map<String, NodeEntity>? nodesById,
  }) {
    final panels = <PanelTelemetry>[];
    final viewportW = totalViewportWidth ?? width;
    _traverseLayout(
      root,
      x: x,
      y: y,
      width: width,
      height: height,
      totalViewportWidth: viewportW,
      nodesById: nodesById,
      panels: panels,
    );
    return panels;
  }

  void _traverseLayout(
    LayoutNode node, {
    required double x,
    required double y,
    required double width,
    required double height,
    required double totalViewportWidth,
    required Map<String, NodeEntity>? nodesById,
    required List<PanelTelemetry> panels,
  }) {
    final isNarrowViewport = totalViewportWidth < 768.0;

    // Se a largura da viewport for menor que 768px, colapsa splits para comportamento de tabs
    if (node.type == 'split' && !isNarrowViewport) {
      final children = node.children;
      if (children.isEmpty) return;

      if (children.length == 1) {
        _traverseLayout(
          children[0],
          x: x,
          y: y,
          width: width,
          height: height,
          totalViewportWidth: totalViewportWidth,
          nodesById: nodesById,
          panels: panels,
        );
        return;
      }

      final ratio = (node.ratio ?? 0.5).clamp(0.1, 0.9);
      final direction = node.direction?.toLowerCase() ?? 'horizontal';

      if (direction == 'vertical') {
        final h1 = height * ratio;
        final h2 = height - h1;
        _traverseLayout(
          children[0],
          x: x,
          y: y,
          width: width,
          height: h1,
          totalViewportWidth: totalViewportWidth,
          nodesById: nodesById,
          panels: panels,
        );
        _traverseLayout(
          children[1],
          x: x,
          y: y + h1,
          width: width,
          height: h2,
          totalViewportWidth: totalViewportWidth,
          nodesById: nodesById,
          panels: panels,
        );
      } else {
        final w1 = width * ratio;
        final w2 = width - w1;
        _traverseLayout(
          children[0],
          x: x,
          y: y,
          width: w1,
          height: height,
          totalViewportWidth: totalViewportWidth,
          nodesById: nodesById,
          panels: panels,
        );
        _traverseLayout(
          children[1],
          x: x + w1,
          y: y,
          width: w2,
          height: height,
          totalViewportWidth: totalViewportWidth,
          nodesById: nodesById,
          panels: panels,
        );
      }
    } else if (node.type == 'tabs' ||
        (node.type == 'split' && isNarrowViewport)) {
      final children = node.children;
      if (children.isEmpty) return;

      final activeIdx =
          (node.activeTabIndex ?? 0).clamp(0, children.length - 1);
      _traverseLayout(
        children[activeIdx],
        x: x,
        y: y,
        width: width,
        height: height,
        totalViewportWidth: totalViewportWidth,
        nodesById: nodesById,
        panels: panels,
      );
    } else {
      // Nó folha (rich_buffer, property_inspector, html_sandbox, etc.)
      var hasTextOverflow = (width < 180.0 || height < 120.0);
      if (node.props['text_overflow'] == true ||
          node.props['has_text_overflow'] == true) {
        hasTextOverflow = true;
      }

      // Se temos o mapa de nós, analisa se o conteúdo textual excede a capacidade geométrica
      if (!hasTextOverflow && nodesById != null) {
        final targetNodeId = (node.props['node_id'] ?? node.id) as String?;
        if (targetNodeId != null && nodesById.containsKey(targetNodeId)) {
          final entity = nodesById[targetNodeId]!;
          final text = entity.data['text'] ?? entity.data['content'];
          if (text is String && text.length > 50) {
            final estimatedCapacity = ((width - 24) / 8) * ((height - 40) / 16);
            if (text.length > estimatedCapacity) {
              hasTextOverflow = true;
            }
          }
        }
      }

      panels.add(
        PanelTelemetry(
          viewId: node.id,
          primitiveType: node.type,
          x: x,
          y: y,
          width: width,
          height: height,
          hasTextOverflow: hasTextOverflow,
        ),
      );
    }
  }

  /// Analisa os painéis registrados ou computados da árvore e compõe o [TelemetryReport].
  TelemetryReport analyze({
    LayoutNode? layoutTree,
    double? width,
    double? height,
    Map<String, NodeEntity>? nodesById,
  }) {
    final effectiveW = width ?? viewportWidth;
    final effectiveH = height ?? viewportHeight;

    final List<PanelTelemetry> panels;
    if (layoutTree != null) {
      panels = computeFromLayoutTree(
        layoutTree,
        width: effectiveW,
        height: effectiveH,
        nodesById: nodesById,
      );
    } else {
      panels = _registeredPanels.values.toList();
    }

    final squeezedPanels = <String>[];
    final textOverflows = <String>[];
    final uiWarnings = <String>[];

    for (final panel in panels) {
      if (panel.isSqueezed) {
        squeezedPanels.add(panel.viewId);
        uiWarnings.add(
          'Painel #${panel.viewId} está espremido (${panel.width.round()}x${panel.height.round()}px < 180px)',
        );
      }
      if (panel.hasTextOverflow) {
        textOverflows.add(panel.viewId);
        uiWarnings.add(
          'Painel #${panel.viewId} apresenta text_overflow',
        );
      }
    }

    return TelemetryReport(
      viewportWidth: effectiveW,
      viewportHeight: effectiveH,
      annotated: false,
      panels: panels,
      squeezedPanels: squeezedPanels,
      textOverflows: textOverflows,
      uiWarnings: uiWarnings,
    );
  }

  /// Captura a imagem PNG da composição visual do layout.
  ///
  /// Se [annotate] for true, desenha caixas delimitadoras de alto contraste e
  /// badges visuais `[#view_id | LxA]`, gerando uma representação com dados visuais
  /// comprovadamente diferentes da imagem sem anotações.
  Future<TelemetryReport> captureScreenshot({
    required bool annotate,
    String? outputPath,
    LayoutNode? layoutTree,
    double? width,
    double? height,
    Map<String, NodeEntity>? nodesById,
  }) async {
    final report = analyze(
      layoutTree: layoutTree,
      width: width,
      height: height,
      nodesById: nodesById,
    );

    final imgW = report.viewportWidth.round().clamp(100, 3840);
    final imgH = report.viewportHeight.round().clamp(100, 2160);

    final canvas = _RgbaCanvas(imgW, imgH);
    // 1. Fundo padrão escuro do Asterism Workspace Canvas (#121316)
    canvas.fill(18, 19, 22, 255);

    // 2. Renderiza os painéis detectados
    for (final panel in report.panels) {
      final px = panel.x.round().clamp(0, imgW - 1);
      final py = panel.y.round().clamp(0, imgH - 1);
      final pw = panel.width.round().clamp(1, imgW - px);
      final ph = panel.height.round().clamp(1, imgH - py);

      // Preenchimento do painel (#1E2026)
      canvas.fillRect(px, py, pw, ph, 30, 32, 38, 255);
      // Borda sutil de estrutura (#2D3139)
      canvas.strokeRect(px, py, pw, ph, 1, 45, 49, 57, 255);

      // Se annotate for true, desenha destaque visual e badges
      if (annotate) {
        final isWarning = panel.isSqueezed || panel.hasTextOverflow;
        // Destaque: Vermelho (#FF5252) para warning, Ciano (#00E5FF) para normal
        final r = isWarning ? 255 : 0;
        final g = isWarning ? 82 : 229;
        final b = isWarning ? 82 : 255;

        // Borda grossa de destaque
        canvas.strokeRect(px, py, pw, ph, 2, r, g, b, 255);

        // Badge visual no topo-esquerdo do painel [#view_id | LxA]
        final badgeText = panel.badgeLabel;
        const charW = 6;
        const charH = 8;
        final badgeW = (badgeText.length * charW + 10).clamp(20, pw);
        final badgeH = (charH + 8).clamp(12, ph);

        // Retângulo de fundo do badge
        canvas.fillRect(px + 2, py + 2, badgeW, badgeH, 15, 17, 20, 240);
        canvas.strokeRect(px + 2, py + 2, badgeW, badgeH, 1, r, g, b, 255);

        // Desenha o texto do badge com a bitmap font
        canvas.drawText(badgeText, px + 6, py + 6, r, g, b);
      }
    }

    // Codifica os bytes no formato PNG RFC 2083
    final pngBytes = _PngEncoder.encodeRgba(
      canvas.pixels,
      imgW,
      imgH,
      metadata: annotate
          ? {
              'Title': 'Asterism Visual Telemetry',
              'Panels': report.panels.map((p) => p.badgeLabel).join('; '),
            }
          : null,
    );

    // Determina o caminho de destino do arquivo PNG
    final resolvedPath = outputPath ??
        '${Directory.systemTemp.path}${Platform.pathSeparator}asterism_screenshot_${DateTime.now().millisecondsSinceEpoch}.png';

    final file = File(resolvedPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(pngBytes, flush: true);

    return TelemetryReport(
      viewportWidth: report.viewportWidth,
      viewportHeight: report.viewportHeight,
      annotated: annotate,
      screenshotPath: resolvedPath,
      panels: report.panels,
      squeezedPanels: report.squeezedPanels,
      textOverflows: report.textOverflows,
      uiWarnings: report.uiWarnings,
    );
  }
}

/// Canvas RGBA em memória para rasterização de alta performance em puro Dart.
class _RgbaCanvas {
  final int width;
  final int height;
  final Uint8List pixels;

  _RgbaCanvas(this.width, this.height) : pixels = Uint8List(width * height * 4);

  void fill(int r, int g, int b, int a) {
    for (int i = 0; i < pixels.length; i += 4) {
      pixels[i] = r;
      pixels[i + 1] = g;
      pixels[i + 2] = b;
      pixels[i + 3] = a;
    }
  }

  void setPixel(int x, int y, int r, int g, int b, int a) {
    if (x < 0 || x >= width || y < 0 || y >= height) return;
    final offset = (y * width + x) * 4;
    pixels[offset] = r;
    pixels[offset + 1] = g;
    pixels[offset + 2] = b;
    pixels[offset + 3] = a;
  }

  void fillRect(int x, int y, int w, int h, int r, int g, int b, int a) {
    final xEnd = (x + w).clamp(0, width);
    final yEnd = (y + h).clamp(0, height);
    final xStart = x.clamp(0, width);
    final yStart = y.clamp(0, height);

    for (int cy = yStart; cy < yEnd; cy++) {
      final rowOffset = cy * width * 4;
      for (int cx = xStart; cx < xEnd; cx++) {
        final offset = rowOffset + (cx * 4);
        pixels[offset] = r;
        pixels[offset + 1] = g;
        pixels[offset + 2] = b;
        pixels[offset + 3] = a;
      }
    }
  }

  void strokeRect(
    int x,
    int y,
    int w,
    int h,
    int thickness,
    int r,
    int g,
    int b,
    int a,
  ) {
    // Top border
    fillRect(x, y, w, thickness, r, g, b, a);
    // Bottom border
    fillRect(x, y + h - thickness, w, thickness, r, g, b, a);
    // Left border
    fillRect(x, y, thickness, h, r, g, b, a);
    // Right border
    fillRect(x + w - thickness, y, thickness, h, r, g, b, a);
  }

  void drawText(String text, int startX, int startY, int r, int g, int b) {
    int curX = startX;
    for (int i = 0; i < text.length; i++) {
      final char = text[i];
      final glyph = _BitmapFont5x7.glyphs[char] ?? _BitmapFont5x7.glyphs['?'];
      if (glyph != null) {
        for (int row = 0; row < 7; row++) {
          final rowBits = glyph[row];
          for (int col = 0; col < 5; col++) {
            if ((rowBits & (1 << (4 - col))) != 0) {
              setPixel(curX + col, startY + row, r, g, b, 255);
            }
          }
        }
      }
      curX += 6;
    }
  }
}

/// Codificador de imagem PNG RFC 2083 em puro Dart.
class _PngEncoder {
  static const List<int> _pngHeader = [
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
  ];

  static Uint8List encodeRgba(
    Uint8List rgbaPixels,
    int width,
    int height, {
    Map<String, String>? metadata,
  }) {
    final output = BytesBuilder(copy: false);
    output.add(_pngHeader);

    // 1. Chunk IHDR
    final ihdrData = ByteData(13);
    ihdrData.setUint32(0, width, Endian.big);
    ihdrData.setUint32(4, height, Endian.big);
    ihdrData.setUint8(8, 8); // 8-bit por canal
    ihdrData.setUint8(9, 6); // RGBA (Color type 6)
    ihdrData.setUint8(10, 0); // Deflate compression
    ihdrData.setUint8(11, 0); // Filter method 0
    ihdrData.setUint8(12, 0); // Non-interlaced
    _addChunk(output, 'IHDR', ihdrData.buffer.asUint8List());

    // 2. Chunks tEXt opcionais para metadados legíveis
    if (metadata != null) {
      for (final entry in metadata.entries) {
        final keyBytes = latin1.encode(entry.key);
        final valBytes = latin1.encode(entry.value);
        final textChunkData = Uint8List(keyBytes.length + 1 + valBytes.length);
        textChunkData.setRange(0, keyBytes.length, keyBytes);
        textChunkData[keyBytes.length] = 0; // null separator
        textChunkData.setRange(
          keyBytes.length + 1,
          textChunkData.length,
          valBytes,
        );
        _addChunk(output, 'tEXt', textChunkData);
      }
    }

    // 3. Monta scanlines com filter byte 0 (None) e comprime com zlib
    final scanlineLength = 1 + width * 4;
    final rawScanlines = Uint8List(height * scanlineLength);

    for (int y = 0; y < height; y++) {
      final destOffset = y * scanlineLength;
      rawScanlines[destOffset] = 0; // Filter 0
      final srcOffset = y * width * 4;
      rawScanlines.setRange(
        destOffset + 1,
        destOffset + scanlineLength,
        rgbaPixels,
        srcOffset,
      );
    }

    final compressedIdat = zlib.encode(rawScanlines);
    _addChunk(output, 'IDAT', Uint8List.fromList(compressedIdat));

    // 4. Chunk IEND
    _addChunk(output, 'IEND', Uint8List(0));

    return output.toBytes();
  }

  static void _addChunk(BytesBuilder builder, String type, Uint8List data) {
    final lengthData = ByteData(4);
    lengthData.setUint32(0, data.length, Endian.big);
    builder.add(lengthData.buffer.asUint8List());

    final typeBytes = ascii.encode(type);
    builder.add(typeBytes);
    builder.add(data);

    // CRC-32 sobre type + data
    final crc = _Crc32.compute(typeBytes, data);
    final crcData = ByteData(4);
    crcData.setUint32(0, crc, Endian.big);
    builder.add(crcData.buffer.asUint8List());
  }
}

/// Implementação padrão IEEE 802.3 CRC-32 para validação de integridade PNG.
class _Crc32 {
  static final List<int> _table = () {
    final table = List<int>.filled(256, 0);
    for (int n = 0; n < 256; n++) {
      int c = n;
      for (int k = 0; k < 8; k++) {
        if ((c & 1) != 0) {
          c = 0xEDB88320 ^ (c >>> 1);
        } else {
          c = c >>> 1;
        }
      }
      table[n] = c & 0xFFFFFFFF;
    }
    return table;
  }();

  static int compute(List<int> chunkType, List<int> chunkData) {
    int c = 0xFFFFFFFF;
    for (final b in chunkType) {
      c = _table[(c ^ b) & 0xFF] ^ (c >>> 8);
    }
    for (final b in chunkData) {
      c = _table[(c ^ b) & 0xFF] ^ (c >>> 8);
    }
    return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }
}

/// Fonte bitmap minimalista 5x7 para caracteres ASCII comuns.
class _BitmapFont5x7 {
  static const Map<String, List<int>> glyphs = {
    ' ': [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
    '!': [0x04, 0x04, 0x04, 0x04, 0x00, 0x00, 0x04],
    '#': [0x0A, 0x0A, 0x1F, 0x0A, 0x1F, 0x0A, 0x0A],
    '(': [0x02, 0x04, 0x08, 0x08, 0x08, 0x04, 0x02],
    ')': [0x08, 0x04, 0x02, 0x02, 0x02, 0x04, 0x08],
    '[': [0x0E, 0x08, 0x08, 0x08, 0x08, 0x08, 0x0E],
    ']': [0x0E, 0x02, 0x02, 0x02, 0x02, 0x02, 0x0E],
    '|': [0x04, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04],
    '-': [0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00],
    '_': [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F],
    '.': [0x00, 0x00, 0x00, 0x00, 0x00, 0x06, 0x06],
    ':': [0x00, 0x06, 0x06, 0x00, 0x06, 0x06, 0x00],
    'x': [0x00, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x00],
    'X': [0x11, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x11],
    '?': [0x0E, 0x11, 0x01, 0x02, 0x04, 0x00, 0x04],
    '0': [0x0E, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0E],
    '1': [0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E],
    '2': [0x0E, 0x11, 0x01, 0x06, 0x08, 0x10, 0x1F],
    '3': [0x1F, 0x02, 0x04, 0x02, 0x01, 0x11, 0x0E],
    '4': [0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02],
    '5': [0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E],
    '6': [0x06, 0x08, 0x10, 0x1E, 0x11, 0x11, 0x0E],
    '7': [0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08],
    '8': [0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E],
    '9': [0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C],
    'A': [0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
    'B': [0x1E, 0x11, 0x11, 0x1E, 0x11, 0x11, 0x1E],
    'C': [0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E],
    'D': [0x1C, 0x12, 0x11, 0x11, 0x11, 0x12, 0x1C],
    'E': [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F],
    'F': [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10],
    'G': [0x0E, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0F],
    'H': [0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
    'I': [0x0E, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E],
    'J': [0x07, 0x02, 0x02, 0x02, 0x02, 0x12, 0x0C],
    'K': [0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11],
    'L': [0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F],
    'M': [0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11],
    'N': [0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11],
    'O': [0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
    'P': [0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10],
    'Q': [0x0E, 0x11, 0x11, 0x11, 0x15, 0x12, 0x0D],
    'R': [0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11],
    'S': [0x0E, 0x11, 0x10, 0x0E, 0x01, 0x11, 0x0E],
    'T': [0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04],
    'U': [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
    'V': [0x11, 0x11, 0x11, 0x11, 0x11, 0x0A, 0x04],
    'W': [0x11, 0x11, 0x11, 0x15, 0x15, 0x15, 0x0A],
    'Y': [0x11, 0x11, 0x0A, 0x04, 0x04, 0x04, 0x04],
    'Z': [0x1F, 0x01, 0x02, 0x04, 0x08, 0x10, 0x1F],
    'a': [0x00, 0x00, 0x0E, 0x01, 0x0F, 0x11, 0x0F],
    'b': [0x10, 0x10, 0x16, 0x19, 0x11, 0x11, 0x1E],
    'c': [0x00, 0x00, 0x0E, 0x10, 0x10, 0x11, 0x0E],
    'd': [0x01, 0x01, 0x0D, 0x13, 0x11, 0x11, 0x0F],
    'e': [0x00, 0x00, 0x0E, 0x11, 0x1F, 0x10, 0x0E],
    'f': [0x06, 0x09, 0x08, 0x1C, 0x08, 0x08, 0x08],
    'g': [0x00, 0x00, 0x0F, 0x11, 0x0F, 0x01, 0x0E],
    'h': [0x10, 0x10, 0x16, 0x19, 0x11, 0x11, 0x11],
    'i': [0x04, 0x00, 0x0C, 0x04, 0x04, 0x04, 0x0E],
    'j': [0x02, 0x00, 0x06, 0x02, 0x02, 0x12, 0x0C],
    'k': [0x10, 0x10, 0x12, 0x14, 0x18, 0x14, 0x12],
    'l': [0x0C, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E],
    'm': [0x00, 0x00, 0x1A, 0x15, 0x15, 0x11, 0x11],
    'n': [0x00, 0x00, 0x16, 0x19, 0x11, 0x11, 0x11],
    'o': [0x00, 0x00, 0x0E, 0x11, 0x11, 0x11, 0x0E],
    'p': [0x00, 0x00, 0x1E, 0x11, 0x1E, 0x10, 0x10],
    'q': [0x00, 0x00, 0x0D, 0x13, 0x0F, 0x01, 0x01],
    'r': [0x00, 0x00, 0x16, 0x19, 0x10, 0x10, 0x10],
    's': [0x00, 0x00, 0x0F, 0x10, 0x0E, 0x01, 0x1E],
    't': [0x08, 0x08, 0x1C, 0x08, 0x08, 0x09, 0x06],
    'u': [0x00, 0x00, 0x11, 0x11, 0x11, 0x13, 0x0D],
    'v': [0x00, 0x00, 0x11, 0x11, 0x11, 0x0A, 0x04],
    'w': [0x00, 0x00, 0x11, 0x11, 0x15, 0x15, 0x0A],
    'y': [0x00, 0x00, 0x11, 0x11, 0x0F, 0x01, 0x0E],
    'z': [0x00, 0x00, 0x1F, 0x02, 0x04, 0x08, 0x1F],
  };
}
