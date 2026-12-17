/// Modèles du chat avec l'agent IA (format de POST /chat, docs/contrats.md section 6).
library;

import 'dart:convert';
import 'dart:typed_data';

enum RoleMessage { utilisateur, assistant }

/// Photo ou message vocal joint à une question.
class PieceJointe {
  final Uint8List octets;

  /// Type du fichier, par exemple « image/jpeg » ou « audio/wav ».
  final String type;

  /// Fichier sur le téléphone (pour l'afficher ou le réécouter dans la conversation).
  final String? chemin;

  /// Durée d'un message vocal.
  final Duration? duree;

  const PieceJointe({required this.octets, required this.type, this.chemin, this.duree});

  bool get estImage => type.startsWith('image/');
  bool get estAudio => type.startsWith('audio/');

  /// Format envoyé au serveur (docs/contrats.md section 6).
  Map<String, dynamic> toJson() => {'mime_type': type, 'data': base64Encode(octets)};
}

/// Outil scientifique appelé par l'agent pour construire sa réponse.
class OutilExecute {
  final String nom;
  final String libelle;
  final String resume;
  final bool succes;

  const OutilExecute({required this.nom, required this.libelle, this.resume = '', this.succes = true});

  factory OutilExecute.fromJson(Map<String, dynamic> json) => OutilExecute(
        nom: (json['tool_name'] ?? '') as String,
        libelle: (json['label'] ?? json['tool_name'] ?? '') as String,
        resume: (json['summary'] ?? '').toString(),
        succes: (json['status'] ?? 'success') == 'success',
      );
}

/// Réponse de l'agent.
class ReponseAgent {
  final String texte;
  final List<OutilExecute> outils;

  /// Action proposée à l'application, par exemple « confirmer_pompe ».
  final String? action;
  final Map<String, dynamic>? donneesAction;

  const ReponseAgent({required this.texte, this.outils = const [], this.action, this.donneesAction});

  factory ReponseAgent.fromJson(Map<String, dynamic> json) => ReponseAgent(
        texte: (json['response'] ?? '') as String,
        outils: ((json['tools_executed'] ?? []) as List)
            .map((e) => OutilExecute.fromJson(e as Map<String, dynamic>))
            .toList(),
        action: json['ui_action'] as String?,
        donneesAction: json['ui_payload'] is Map<String, dynamic> ? json['ui_payload'] as Map<String, dynamic> : null,
      );
}

/// Un message affiché dans la conversation.
class MessageChat {
  final RoleMessage role;
  final String texte;
  final List<OutilExecute> outils;
  final String? action;
  final Map<String, dynamic>? donneesAction;
  final DateTime instant;

  /// Photo jointe par l'utilisateur.
  final PieceJointe? image;

  /// Message vocal enregistré par l'utilisateur.
  final PieceJointe? audio;

  /// Vrai une fois que l'utilisateur a confirmé ou refusé l'action proposée.
  bool actionTraitee;

  MessageChat({
    required this.role,
    required this.texte,
    this.outils = const [],
    this.action,
    this.donneesAction,
    DateTime? instant,
    this.actionTraitee = false,
    this.image,
    this.audio,
  }) : instant = instant ?? DateTime.now();

  factory MessageChat.depuisReponse(ReponseAgent r) => MessageChat(
        role: RoleMessage.assistant,
        texte: r.texte,
        outils: r.outils,
        action: r.action,
        donneesAction: r.donneesAction,
      );

  /// Format attendu par l'agent pour l'historique.
  Map<String, dynamic> versHistorique() => {
        'role': role == RoleMessage.utilisateur ? 'user' : 'assistant',
        'content': [
          if (image != null) '[photo envoyée]',
          if (audio != null) '[message vocal]',
          if (texte.isNotEmpty) texte,
        ].join(' '),
      };
}
