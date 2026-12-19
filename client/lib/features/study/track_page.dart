import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/tokens.dart';
import '../../data/api/api_failure.dart';
import '../../data/model/study_models.dart';
import '../../widgets/empty_view.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../map/map_scaffold.dart';
import '../map/map_view.dart';
import 'study_api.dart';
import 'track_replay.dart';

/// 轨迹回放页（手册 4-2，12-05）。
///
/// 三块内容：
///   1. 地图：有效样本段画实线，无效样本段画浅色虚线；
///   2. 时间轴：可拖动，拖动/播放时地图上的「当前位置」点跟着走；
///   3. 信息条：有效驻留秒数、暂停次数、暂停原因。
///
/// 数据来自 `GET /study/tasks/{id}/track`（董欣毓）；页面只消费，不自己造点。
class TrackPage extends StatefulWidget {
  const TrackPage({
    super.key,
    required this.api,
    required this.taskId,
    this.snapshot,
    this.mapBuilder,
  });

  final StudyApi api;
  final String taskId;

  /// 任务快照（可选）：带权威的有效驻留秒数与暂停原因时优先使用。
  final TaskSnapshot? snapshot;

  /// 测试注入：替换真实地图，避免依赖瓦片网络。
  final MapScaffoldMapBuilder? mapBuilder;

  @override
  State<TrackPage> createState() => _TrackPageState();
}

class _TrackPageState extends State<TrackPage> {
  late Future<TrackView> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.api.track(widget.taskId);
  }

  void _reload() {
    setState(() {
      _future = widget.api.track(widget.taskId);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        foregroundColor: AppColors.text,
        elevation: 0,
        title: const Text('轨迹回放'),
      ),
      body: SafeArea(
        child: FutureBuilder<TrackView>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView(message: '正在读取轨迹…');
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              final message =
                  error is ApiFailure ? error.message : '轨迹加载失败，请重试';
              return ErrorView(message: message, onRetry: _reload);
            }
            final view = snapshot.data;
            if (view == null || view.isEmpty) {
              return const EmptyView(
                title: '这条任务还没有轨迹点',
                message: '开始驻留采样后再回来看回放。',
                icon: Icons.route_outlined,
              );
            }
            return _TrackReplayView(
              key: const Key('track-replay'),
              view: view,
              snapshot: widget.snapshot,
              mapBuilder: widget.mapBuilder,
            );
          },
        ),
      ),
    );
  }
}

class _TrackReplayView extends StatefulWidget {
  const _TrackReplayView({
    super.key,
    required this.view,
    this.snapshot,
    this.mapBuilder,
  });

  final TrackView view;
  final TaskSnapshot? snapshot;
  final MapScaffoldMapBuilder? mapBuilder;

  @override
  State<_TrackReplayView> createState() => _TrackReplayViewState();
}

class _TrackReplayViewState extends State<_TrackReplayView> {
  static const Duration _playInterval = Duration(milliseconds: 700);

  final MapViewController _map = MapViewController();
  int _index = 0;
  bool _playing = false;
  Timer? _timer;

  List<TrackPoint> get _points => widget.view.points;

  TrackPoint get _current => _points[_index];

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _select(int index) {
    final next = index.clamp(0, _points.length - 1);
    if (next == _index) return;
    setState(() => _index = next);
    _map.moveTo(_latLng(_points[next]), zoom: 16.5);
  }

  void _togglePlay() {
    if (_playing) {
      _stop();
      return;
    }
    if (_index >= _points.length - 1) _select(0);
    setState(() => _playing = true);
    _timer = Timer.periodic(_playInterval, (_) {
      if (!mounted) return;
      if (_index >= _points.length - 1) {
        _stop();
        return;
      }
      _select(_index + 1);
    });
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    if (mounted) setState(() => _playing = false);
  }

  @override
  Widget build(BuildContext context) {
    return MapScaffold(
      controller: _map,
      initialCenter: _latLng(_points.first),
      initialZoom: 17,
      trackPolylines: _buildPolylines(),
      markers: _buildMarkers(),
      info: _buildPanel(),
      mapBuilder: widget.mapBuilder,
    );
  }

  List<LatLng> _positions() =>
      <LatLng>[for (final point in _points) _latLng(point)];

  static LatLng _latLng(TrackPoint point) =>
      LatLng(point.latitude, point.longitude);

  /// 有效段实线、无效段浅色虚线（手册 4-2 第 1 步）。
  ///
  /// 只画到当前时间轴位置为止：拖动时间轴（或播放）时线逐渐增长。
  List<Polyline> _buildPolylines() {
    return <Polyline>[
      for (final segment in visibleTrackSegments(_points, _index))
        Polyline(
          points: <LatLng>[_latLng(segment.from), _latLng(segment.to)],
          strokeWidth: segment.valid ? 4 : 3,
          color: AppColors.track.withValues(alpha: segment.valid ? 0.9 : 0.35),
          pattern: segment.valid
              ? const StrokePattern.solid()
              : StrokePattern.dashed(segments: const <double>[6, 6]),
        ),
    ];
  }

  List<Marker> _buildMarkers() {
    final positions = _positions();
    return <Marker>[
      if (positions.length > 1)
        Marker(
          point: positions.first,
          width: 34,
          height: 24,
          alignment: Alignment.center,
          child: const _TrackEdgeLabel(text: '起', color: AppColors.secondaryText),
        ),
      if (positions.length > 1)
        Marker(
          point: positions.last,
          width: 34,
          height: 24,
          alignment: Alignment.center,
          child: const _TrackEdgeLabel(text: '终', color: AppColors.secondaryText),
        ),
      Marker(
        key: const Key('track-current-marker'),
        point: positions[_index],
        width: 44,
        height: 44,
        alignment: Alignment.center,
        child: _CurrentTrackDot(valid: _current.valid),
      ),
    ];
  }

  int get _effectiveSeconds =>
      widget.snapshot?.effectiveSeconds ?? trackDwellSeconds(_points);

  int get _pauseCount => trackPauseCount(_points);

  String? get _pauseReason {
    final reason = trackPauseReason(_points, serverReason: widget.snapshot?.pauseReason);
    return reason == null ? null : _pauseReasonLabel(reason);
  }

  /// 服务端暂停原因是枚举（OUTSIDE / NO_SIGNAL），页面显示中文；
  /// 从无效点推断出的原因已经是中文，原样返回。
  static String _pauseReasonLabel(String reason) => switch (reason) {
        'OUTSIDE' => '离开区域',
        'NO_SIGNAL' => '定位信号中断',
        _ => reason,
      };

  Widget _buildPanel() {
    final current = _current;
    final last = _points.length - 1;
    return ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        const Text(
          '轨迹回放',
          style: TextStyle(
            fontSize: AppFontSizes.body,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: AppSpacing.base * 2),
        _InfoRow(label: '有效驻留', value: '$_effectiveSeconds 秒'),
        _InfoRow(label: '暂停次数', value: '$_pauseCount 次'),
        _InfoRow(label: '暂停原因', value: _pauseReason ?? '无'),
        const Divider(height: AppSpacing.base * 6, color: AppColors.divider),
        Text(
          '第 ${_index + 1} / ${_points.length} 点',
          style: const TextStyle(
            fontSize: AppFontSizes.body,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: AppSpacing.base),
        Text(
          '${_formatTime(current.sampledAt)} · ${current.valid ? '有效' : '无效'} · ${_stateLabel(current.state)}',
          style: const TextStyle(
            fontSize: AppFontSizes.secondary,
            color: AppColors.text,
          ),
        ),
        Text(
          '${current.latitude.toStringAsFixed(6)}, ${current.longitude.toStringAsFixed(6)}',
          style: const TextStyle(
            fontSize: AppFontSizes.secondary,
            color: AppColors.secondaryText,
          ),
        ),
        if (last > 0) ...<Widget>[
          Slider(
            key: const Key('track-slider'),
            value: _index.toDouble(),
            min: 0,
            max: last.toDouble(),
            divisions: last,
            label: _formatTime(current.sampledAt),
            onChanged: (value) => _select(value.round()),
          ),
          Row(
            children: <Widget>[
              Text(
                _formatTime(_points.first.sampledAt),
                style: const TextStyle(
                  fontSize: AppFontSizes.secondary,
                  color: AppColors.secondaryText,
                ),
              ),
              const Spacer(),
              Text(
                _formatTime(_points.last.sampledAt),
                style: const TextStyle(
                  fontSize: AppFontSizes.secondary,
                  color: AppColors.secondaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.base * 2),
          OutlinedButton.icon(
            key: const Key('track-play-button'),
            onPressed: _togglePlay,
            icon: Icon(_playing ? Icons.pause : Icons.play_arrow, size: 18),
            label: Text(_playing ? '暂停回放' : '播放回放'),
          ),
        ],
        const SizedBox(height: AppSpacing.base * 2),
        const Text(
          '实线＝有效样本，浅色虚线＝无效样本。拖动时间轴，地图上的当前位置点会跟着走。',
          style: TextStyle(
            fontSize: AppFontSizes.secondary,
            color: AppColors.secondaryText,
            height: 1.6,
          ),
        ),
      ],
    );
  }

  static String _formatTime(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  static String _stateLabel(String state) => switch (state) {
        'WAITING' => '等待进入区域',
        'DWELLING' => '驻留中',
        'PAUSED' => '已暂停',
        'TRIGGERED' => '已出现精灵',
        'ENDED' => '已结束',
        _ => state,
      };
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.base),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(
              fontSize: AppFontSizes.secondary,
              color: AppColors.secondaryText,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(
              fontSize: AppFontSizes.secondary,
              color: AppColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackEdgeLabel extends StatelessWidget {
  const _TrackEdgeLabel({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.divider),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// 当前回放位置的圆点：有效点主色，无效点浅色。
class _CurrentTrackDot extends StatelessWidget {
  const _CurrentTrackDot({required this.valid});

  final bool valid;

  @override
  Widget build(BuildContext context) {
    final color = valid ? AppColors.track : AppColors.track.withValues(alpha: 0.4);
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.22),
        border: Border.all(color: Colors.white, width: 2),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
