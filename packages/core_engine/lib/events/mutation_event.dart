import 'dart:convert';
import 'package:meta/meta.dart';

/// Modelo DTO imutável que representa um evento de mutação no grafo ou modelo de dados.
@immutable
class MutationEvent {
  final String eventId;
  final String command;
  final List<String> affectedIds;
  final Map<String, dynamic>? beforeState;
  final Map<String, dynamic>? afterState;
  final int timestamp;

  const MutationEvent({
    required this.eventId,
    required this.command,
    required this.affectedIds,
    this.beforeState,
    this.afterState,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() {
    return {
      'event_id': eventId,
      'command': command,
      'affected_ids': affectedIds,
      if (beforeState != null) 'before_state': beforeState,
      if (afterState != null) 'after_state': afterState,
      'timestamp': timestamp,
    };
  }

  factory MutationEvent.fromJson(Map<String, dynamic> json) {
    final eventId = (json['event_id'] ?? json['eventId']) as String;
    final command = json['command'] as String;

    List<String> parsedAffectedIds = [];
    final rawAffected = json['affected_ids'] ??
        json['affectedIds'] ??
        json['affected_ids_json'];
    if (rawAffected is List) {
      parsedAffectedIds = rawAffected.map((e) => e.toString()).toList();
    } else if (rawAffected is String && rawAffected.isNotEmpty) {
      final decoded = jsonDecode(rawAffected);
      if (decoded is List) {
        parsedAffectedIds = decoded.map((e) => e.toString()).toList();
      }
    }

    Map<String, dynamic>? parsedBefore;
    final rawBefore = json['before_state'] ??
        json['beforeState'] ??
        json['before_state_json'];
    if (rawBefore is Map<String, dynamic>) {
      parsedBefore = rawBefore;
    } else if (rawBefore is String && rawBefore.isNotEmpty) {
      final decoded = jsonDecode(rawBefore);
      if (decoded is Map<String, dynamic>) {
        parsedBefore = decoded;
      }
    }

    Map<String, dynamic>? parsedAfter;
    final rawAfter =
        json['after_state'] ?? json['afterState'] ?? json['after_state_json'];
    if (rawAfter is Map<String, dynamic>) {
      parsedAfter = rawAfter;
    } else if (rawAfter is String && rawAfter.isNotEmpty) {
      final decoded = jsonDecode(rawAfter);
      if (decoded is Map<String, dynamic>) {
        parsedAfter = decoded;
      }
    }

    final rawTimestamp = json['timestamp'];
    final timestamp = (rawTimestamp is num)
        ? rawTimestamp.toInt()
        : DateTime.now().millisecondsSinceEpoch;

    return MutationEvent(
      eventId: eventId,
      command: command,
      affectedIds: List.unmodifiable(parsedAffectedIds),
      beforeState: parsedBefore != null ? Map.unmodifiable(parsedBefore) : null,
      afterState: parsedAfter != null ? Map.unmodifiable(parsedAfter) : null,
      timestamp: timestamp,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MutationEvent) return false;
    if (other.eventId != eventId ||
        other.command != command ||
        other.timestamp != timestamp ||
        other.affectedIds.length != affectedIds.length) {
      return false;
    }
    for (var i = 0; i < affectedIds.length; i++) {
      if (affectedIds[i] != other.affectedIds[i]) return false;
    }
    return jsonEncode(beforeState) == jsonEncode(other.beforeState) &&
        jsonEncode(afterState) == jsonEncode(other.afterState);
  }

  @override
  int get hashCode => Object.hash(
        eventId,
        command,
        Object.hashAll(affectedIds),
        timestamp,
      );

  @override
  String toString() =>
      'MutationEvent(eventId: $eventId, command: $command, affectedIds: $affectedIds, timestamp: $timestamp)';
}
