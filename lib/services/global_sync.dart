import 'package:flutter/foundation.dart';
import 'widget_updater.dart';

enum SyncSource {
  toWatch,
  calendar,
  episodeInfo,
  seriesInfo,
}

class SyncEvent {
  final int id;
  final SyncSource source;
  final String? seriesId;
  final String? episodeId;
  final bool isBulkOrSeriesChange;
  bool widgetRefreshHandled;

  SyncEvent({
    required this.id,
    required this.source,
    this.seriesId,
    this.episodeId,
    this.isBulkOrSeriesChange = false,
    this.widgetRefreshHandled = false,
  });
}

class GlobalSync {
  static int _seq = 0;
  static final ValueNotifier<SyncEvent?> trigger = ValueNotifier<SyncEvent?>(null);

  static void notify({
    SyncSource source = SyncSource.episodeInfo,
    String? seriesId,
    String? episodeId,
    bool isBulkOrSeriesChange = false,
    bool widgetHandled = false,
  }) {
    final event = SyncEvent(
      id: ++_seq,
      source: source,
      seriesId: seriesId,
      episodeId: episodeId,
      isBulkOrSeriesChange: isBulkOrSeriesChange,
      widgetRefreshHandled: widgetHandled,
    );
    trigger.value = event;

    if (!event.widgetRefreshHandled) {
      WidgetUpdater.refresh();
    }
  }
}