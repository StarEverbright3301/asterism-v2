import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  group('WorkspaceManager & SQLite WAL Lifecycle (Slice 6.2)', () {
    late Directory tempDir;
    late WorkspaceManager manager;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('asterism_wm_test_');
      manager = WorkspaceManager(baseConfigDir: tempDir.path);
    });

    tearDown(() async {
      await manager.dispose();
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('StarterPresetType metadata matches Welcome Hub mold', () {
      expect(StarterPresetType.fantasyWriter.id, equals('fantasy_writer'));
      expect(StarterPresetType.fantasyWriter.title,
          equals('Escritor de Fantasia'));
      expect(StarterPresetType.fantasyWriter.iconGlyph, equals('✎'));
      expect(StarterPresetType.fantasyWriter.defaultWorldName,
          equals('Crônicas de Vhal'));

      expect(StarterPresetType.rpgMaster.id, equals('rpg_master'));
      expect(StarterPresetType.rpgMaster.title, equals('Mestre de RPG'));
      expect(StarterPresetType.rpgMaster.iconGlyph, equals('♜'));
      expect(StarterPresetType.rpgMaster.defaultWorldName,
          equals('Campanha de Valdoria'));

      expect(StarterPresetType.loreResearcher.id, equals('lore_researcher'));
      expect(StarterPresetType.loreResearcher.title,
          equals('Pesquisador de Lore'));
      expect(StarterPresetType.loreResearcher.iconGlyph, equals('◎'));
      expect(StarterPresetType.loreResearcher.defaultWorldName,
          equals('Arquivo de Kyralin'));

      expect(StarterPresetType.magicSystem.id, equals('magic_system'));
      expect(StarterPresetType.magicSystem.title, equals('Sistema de Magia'));
      expect(StarterPresetType.magicSystem.iconGlyph, equals('✶'));
      expect(StarterPresetType.magicSystem.defaultWorldName,
          equals('Sistema de Magia Runa'));
    });

    test('RecentWorkspaceEntry formats size and relative time accurately', () {
      final now = DateTime.now();
      final entryNow = RecentWorkspaceEntry(
        name: 'Mundo A',
        dbPath: '/tmp/a.db',
        nodeCount: 18,
        fileSizeBytes: 49152,
        lastOpenedAt: now.subtract(const Duration(seconds: 20)),
      );
      expect(entryNow.formattedSize, equals('48.0 KB'));
      expect(entryNow.relativeTimeLabel, equals('agora'));

      final entryMb = RecentWorkspaceEntry(
        name: 'Mundo B',
        dbPath: '/tmp/b.db',
        nodeCount: 142,
        fileSizeBytes: (12.4 * 1024 * 1024).round(),
        lastOpenedAt: now.subtract(const Duration(hours: 2)),
      );
      expect(entryMb.formattedSize, equals('12.4 MB'));
      expect(entryMb.relativeTimeLabel, equals('há 2 h'));

      final entryYesterday = RecentWorkspaceEntry(
        name: 'Mundo C',
        dbPath: '/tmp/c.db',
        nodeCount: 5,
        fileSizeBytes: 512,
        lastOpenedAt: now.subtract(const Duration(hours: 28)),
      );
      expect(entryYesterday.formattedSize, equals('512 B'));
      expect(entryYesterday.relativeTimeLabel, equals('ontem'));

      final json = entryMb.toJson();
      final restored = RecentWorkspaceEntry.fromJson(json);
      expect(restored.name, equals(entryMb.name));
      expect(restored.dbPath, equals(entryMb.dbPath));
      expect(restored.nodeCount, equals(entryMb.nodeCount));
      expect(restored.fileSizeBytes, equals(entryMb.fileSizeBytes));
    });

    test(
        'createFromPreset populates all 4StarterPresetTypes with 4 atoms and active split view',
        () async {
      // 1. Fantasy Writer (Crônicas de Vhal)
      final sessionVhal = await manager.createFromPreset(
        StarterPresetType.fantasyWriter,
      );
      expect(sessionVhal.name, equals('Crônicas de Vhal'));
      expect(File(sessionVhal.dbPath).existsSync(), isTrue);

      final vhalNodes = await sessionVhal.repository.queryNodes();
      final vhalLabels = vhalNodes.map((n) => n.label).toList();
      expect(vhalLabels, contains('Lyra Vhal'));
      expect(vhalLabels, contains('Mestre Oren'));
      expect(vhalLabels, contains('Ilha Serrana'));
      expect(
        vhalLabels.any((l) => l.startsWith('Capítulo 01')),
        isTrue,
      );
      expect(vhalLabels, contains('Chama Fractal'));

      // Check folder tags
      final lyra = vhalNodes.firstWhere((n) => n.label == 'Lyra Vhal');
      expect(lyra.tags, contains('folder:Personagens'));
      final ilha = vhalNodes.firstWhere((n) => n.label == 'Ilha Serrana');
      expect(ilha.tags, contains('folder:Locais'));
      final chama = vhalNodes.firstWhere((n) => n.label == 'Chama Fractal');
      expect(chama.tags, contains('folder:Runas'));

      // Check edges
      final vhalEdges = await sessionVhal.repository.queryEdges();
      expect(vhalEdges.length, greaterThanOrEqualTo(3));

      // Check active ViewDefinition ("Visão de Mundo" with graph_canvas + rich_buffer)
      final activeView = await sessionVhal.repository.getActiveView();
      expect(activeView, isNotNull);
      expect(activeView!.name, equals('Visão de Mundo'));
      expect(activeView.layoutTreeJson, contains('graph_canvas'));
      expect(activeView.layoutTreeJson, contains('rich_buffer'));

      // 2. RPG Master
      final sessionRpg = await manager.createFromPreset(
        StarterPresetType.rpgMaster,
      );
      expect(sessionRpg.name, equals('Campanha de Valdoria'));
      expect(await sessionRpg.repository.countNodes(), greaterThanOrEqualTo(4));
      expect(await sessionRpg.repository.getActiveView(), isNotNull);

      // 3. Lore Researcher
      final sessionLore = await manager.createFromPreset(
        StarterPresetType.loreResearcher,
      );
      expect(sessionLore.name, equals('Arquivo de Kyralin'));
      expect(
          await sessionLore.repository.countNodes(), greaterThanOrEqualTo(4));
      expect(await sessionLore.repository.getActiveView(), isNotNull);

      // 4. Magic System
      final sessionMagic = await manager.createFromPreset(
        StarterPresetType.magicSystem,
      );
      expect(sessionMagic.name, equals('Sistema de Magia Runa'));
      expect(
          await sessionMagic.repository.countNodes(), greaterThanOrEqualTo(4));
      expect(await sessionMagic.repository.getActiveView(), isNotNull);

      final recents = manager.listRecentWorkspaces();
      expect(recents.length, equals(4));
      expect(recents.first.name, equals('Sistema de Magia Runa'));
    });

    test(
        'createBlankWorld creates world with active initial writing view and node',
        () async {
      final session = await manager.createBlankWorld('Meu Mundo Novo');
      expect(session.name, equals('Meu Mundo Novo'));
      expect(await session.repository.countNodes(), greaterThanOrEqualTo(1));
      final activeView = await session.repository.getActiveView();
      expect(activeView, isNotNull);
      expect(activeView!.layoutTreeJson, contains('rich_buffer'));
    });

    test(
        'Hot-Swap on Windows (Blindagem #1): truncates WAL, releases OS file locks on World A when switching to World B, and persists all data',
        () async {
      final worldAPath =
          '${tempDir.path}${Platform.pathSeparator}world_a.asterism.db';
      final worldBPath =
          '${tempDir.path}${Platform.pathSeparator}world_b.asterism.db';

      // 1. Open World A and write custom nodes
      final sessionA = await manager.createFromPreset(
        StarterPresetType.fantasyWriter,
        customName: 'Mundo A',
        customDbPath: worldAPath,
      );

      await sessionA.repository.upsertNode(
        NodeEntity(
          id: 'custom_hero',
          label: 'Kaelen de Vhal',
          tags: const ['folder:Personagens'],
          contentMd: '# Kaelen\nGuardiao da Chama.',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      final countBeforeSwap = await sessionA.repository.countNodes();

      // Subscribe to watchNodes on World A before hot-swap to verify clean stream closure
      final streamEvents = <List<NodeEntity>>[];
      final sub = sessionA.repository.watchNodes().listen(streamEvents.add);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(streamEvents, isNotEmpty);

      // 2. Hot-Swap to World B
      final sessionB = await manager.createBlankWorld(
        'Mundo B',
        customDbPath: worldBPath,
      );
      expect(manager.currentSession?.dbPath, equals(worldBPath));
      expect(sessionB.name, equals('Mundo B'));

      await sub.cancel();

      // 3. Verify World A's .asterism.db is NOT locked by Windows OS:
      //    - WAL file is either removed or truncated to 0 bytes
      //    - File can be renamed and renamed back without FileSystemException (OS lock check)
      final walFileA = File('$worldAPath-wal');
      if (walFileA.existsSync()) {
        expect(walFileA.lengthSync(), equals(0));
      }

      final dbFileA = File(worldAPath);
      final renamedPathA = '$worldAPath.renamed_check';
      expect(() => dbFileA.renameSync(renamedPathA), returnsNormally);
      File(renamedPathA).renameSync(worldAPath);

      // 4. Hot-Swap back to World A and confirm all data persisted
      final reopenedA =
          await manager.openWorkspace(worldAPath, name: 'Mundo A');
      expect(await reopenedA.repository.countNodes(), equals(countBeforeSwap));
      final hero = await reopenedA.repository.getNode('custom_hero');
      expect(hero, isNotNull);
      expect(hero!.label, equals('Kaelen de Vhal'));
    });

    test(
        'Export to JSON and Import/Clone from JSON creates an identical .asterism.db',
        () async {
      await manager.createFromPreset(StarterPresetType.fantasyWriter);
      final originalCount =
          await manager.currentSession!.repository.countNodes();
      final originalEdges =
          await manager.currentSession!.repository.queryEdges();
      final originalSchemas =
          await manager.currentSession!.repository.listSchemas();

      final exportJsonPath =
          '${tempDir.path}${Platform.pathSeparator}exported_vhal.json';
      await manager.exportCurrentToJsonFile(exportJsonPath);

      final exportedFile = File(exportJsonPath);
      expect(exportedFile.existsSync(), isTrue);
      final decodedJson =
          jsonDecode(exportedFile.readAsStringSync()) as Map<String, dynamic>;
      expect(decodedJson['schemas'], isA<List<dynamic>>());
      expect(decodedJson['nodes'], isA<List<dynamic>>());
      expect(decodedJson['edges'], isA<List<dynamic>>());
      expect(decodedJson['views'], isA<List<dynamic>>());

      final clonedDbPath =
          '${tempDir.path}${Platform.pathSeparator}cloned_vhal.asterism.db';
      final importedSession = await manager.importFromJsonFile(
        exportJsonPath,
        targetDbPath: clonedDbPath,
      );

      expect(importedSession.dbPath, equals(clonedDbPath));
      expect(
        await importedSession.repository.countNodes(),
        equals(originalCount),
      );
      expect(
        (await importedSession.repository.queryEdges()).length,
        equals(originalEdges.length),
      );
      expect(
        (await importedSession.repository.listSchemas()).length,
        equals(originalSchemas.length),
      );
      final activeView = await importedSession.repository.getActiveView();
      expect(activeView, isNotNull);
      expect(activeView!.name, equals('Visão de Mundo'));
    });

    test(
        'compactDatabase executes WAL checkpoint TRUNCATE + VACUUM safely without SQLITE_BUSY while watchNodes is active',
        () async {
      final session = await manager.createFromPreset(
        StarterPresetType.fantasyWriter,
      );

      final observedLists = <List<NodeEntity>>[];
      final errors = <Object>[];
      final sub = session.repository.watchNodes().listen(
            observedLists.add,
            onError: errors.add,
          );

      // Insert and delete several nodes to create free pages
      for (int i = 0; i < 25; i++) {
        await session.repository.upsertNode(
          NodeEntity(
            id: 'temp_node_$i',
            label: 'Temp $i',
            contentMd: 'Conteúdo extenso ' * 50,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );
      }
      for (int i = 0; i < 25; i++) {
        await session.repository.deleteNode('temp_node_$i');
      }

      await expectLater(session.repository.compactDatabase(), completes);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(errors, isEmpty);
      expect(observedLists, isNotEmpty);

      await sub.cancel();
    });
  });
}
