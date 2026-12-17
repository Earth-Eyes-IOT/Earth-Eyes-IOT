import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Utilisateur connecté.
class Utilisateur {
  final String id;
  final String? email;
  final String? nom;
  final String? photo;
  final bool emailVerifie;

  const Utilisateur({required this.id, this.email, this.nom, this.photo, this.emailVerifie = false});

  /// Nom affiché : le nom du compte Google, sinon le début de l'e-mail.
  String get nomAffiche {
    if (nom != null && nom!.trim().isNotEmpty) return nom!;
    if (email != null && email!.contains('@')) return email!.split('@').first;
    return 'Utilisateur';
  }
}

/// Erreur de connexion, avec un message compréhensible.
class ErreurAuth implements Exception {
  final String message;
  const ErreurAuth(this.message);

  @override
  String toString() => message;
}

/// Connexion à l'application : e-mail et mot de passe, ou compte Google.
abstract class ServiceAuth {
  /// Service utilisé par l'application (pour ajouter le jeton aux requêtes du serveur).
  static ServiceAuth? actuel;

  /// Utilisateur connecté, ou null.
  Utilisateur? get utilisateur;

  /// Change à chaque connexion ou déconnexion.
  Stream<Utilisateur?> get changements;

  Future<void> connexionEmail(String email, String motDePasse);

  Future<void> inscriptionEmail(String email, String motDePasse);

  Future<void> connexionGoogle();

  Future<void> motDePasseOublie(String email);

  Future<void> deconnexion();

  /// Jeton Firebase à envoyer au serveur (en-tête Authorization), renouvelé automatiquement.
  Future<String?> jeton();
}

/// Implémentation avec Firebase Authentication.
class FirebaseServiceAuth implements ServiceAuth {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  Future<void>? _initGoogle;

  Utilisateur? _convertir(User? u) => u == null
      ? null
      : Utilisateur(
          id: u.uid,
          email: u.email,
          nom: u.displayName,
          photo: u.photoURL,
          emailVerifie: u.emailVerified,
        );

  @override
  Utilisateur? get utilisateur => _convertir(_auth.currentUser);

  @override
  Stream<Utilisateur?> get changements => _auth.authStateChanges().map(_convertir);

  @override
  Future<void> connexionEmail(String email, String motDePasse) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email.trim(), password: motDePasse);
    } on FirebaseAuthException catch (e) {
      throw ErreurAuth(_message(e.code));
    }
  }

  @override
  Future<void> inscriptionEmail(String email, String motDePasse) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: motDePasse);
      // L'e-mail de vérification n'empêche pas d'utiliser l'application.
      unawaited(cred.user?.sendEmailVerification().catchError((_) {}));
    } on FirebaseAuthException catch (e) {
      throw ErreurAuth(_message(e.code));
    }
  }

  @override
  Future<void> connexionGoogle() async {
    final google = GoogleSignIn.instance;
    try {
      // L'identifiant OAuth est lu dans google-services.json.
      await (_initGoogle ??= google.initialize());
      final compte = await google.authenticate();
      final idToken = compte.authentication.idToken;
      if (idToken == null) throw const ErreurAuth('Google n\'a pas renvoyé de jeton. Réessayez.');
      await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const ErreurAuth('Connexion Google annulée.');
      }
      throw ErreurAuth('Connexion Google impossible (${e.code.name}). '
          'Vérifiez que Google est activé dans Firebase et que l\'empreinte SHA-1 est ajoutée.');
    } on FirebaseAuthException catch (e) {
      throw ErreurAuth(_message(e.code));
    }
  }

  @override
  Future<void> motDePasseOublie(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw ErreurAuth(_message(e.code));
    }
  }

  @override
  Future<void> deconnexion() async {
    try {
      if (_initGoogle != null) await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Pas de session Google : rien à faire.
    }
    await _auth.signOut();
  }

  @override
  Future<String?> jeton() async => _auth.currentUser?.getIdToken();

  static String _message(String code) {
    switch (code) {
      case 'invalid-email':
        return 'Adresse e-mail invalide.';
      case 'user-disabled':
        return 'Ce compte a été désactivé.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'E-mail ou mot de passe incorrect.';
      case 'email-already-in-use':
        return 'Un compte existe déjà avec cet e-mail.';
      case 'weak-password':
        return 'Mot de passe trop faible (au moins 6 caractères).';
      case 'too-many-requests':
        return 'Trop de tentatives. Réessayez dans quelques minutes.';
      case 'network-request-failed':
        return 'Pas de connexion Internet.';
      case 'operation-not-allowed':
        return 'Ce mode de connexion n\'est pas activé dans Firebase.';
      case 'account-exists-with-different-credential':
        return 'Cet e-mail est déjà utilisé avec un autre mode de connexion.';
      default:
        return 'Connexion impossible ($code).';
    }
  }
}
