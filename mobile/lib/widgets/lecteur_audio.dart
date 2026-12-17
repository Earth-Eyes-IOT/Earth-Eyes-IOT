import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

/// Lecture d'un message vocal dans la conversation.
class LecteurAudio extends StatefulWidget {
  final String chemin;
  final Duration? duree;
  final Color couleur;

  const LecteurAudio({super.key, required this.chemin, this.duree, required this.couleur});

  @override
  State<LecteurAudio> createState() => _LecteurAudioState();
}

class _LecteurAudioState extends State<LecteurAudio> {
  final _lecteur = AudioPlayer();
  final List<StreamSubscription<dynamic>> _abonnements = [];
  bool _lecture = false;
  Duration _position = Duration.zero;

  @override
  void initState() {
    super.initState();
    _abonnements
      ..add(_lecteur.onPlayerComplete.listen((_) {
        if (mounted) setState(() {
          _lecture = false;
          _position = Duration.zero;
        });
      }))
      ..add(_lecteur.onPositionChanged.listen((p) {
        if (mounted) setState(() => _position = p);
      }));
  }

  @override
  void dispose() {
    for (final a in _abonnements) {
      a.cancel();
    }
    _lecteur.dispose();
    super.dispose();
  }

  Future<void> _basculer() async {
    if (_lecture) {
      await _lecteur.pause();
      setState(() => _lecture = false);
    } else {
      setState(() => _lecture = true);
      try {
        if (_position == Duration.zero) {
          await _lecteur.play(DeviceFileSource(widget.chemin));
        } else {
          await _lecteur.resume();
        }
      } catch (_) {
        if (mounted) setState(() => _lecture = false);
      }
    }
  }

  static String _format(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final total = widget.duree ?? Duration.zero;
    final progression = total.inMilliseconds == 0 ? 0.0 : (_position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    return SizedBox(
      width: 200,
      child: Row(
        children: [
          IconButton(
            tooltip: _lecture ? 'Pause' : 'Écouter',
            onPressed: _basculer,
            icon: Icon(_lecture ? Icons.pause_circle_filled : Icons.play_circle_filled, color: widget.couleur, size: 32),
          ),
          Expanded(
            child: LinearProgressIndicator(
              value: progression,
              color: widget.couleur,
              backgroundColor: widget.couleur.withAlpha(60),
              minHeight: 3,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _format(_lecture || _position > Duration.zero ? _position : total),
            style: TextStyle(color: widget.couleur, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
