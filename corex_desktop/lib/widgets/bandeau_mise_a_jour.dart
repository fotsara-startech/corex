import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../utils/rechargement_page.dart';

/// Identifiant du build, fixé à la compilation par `deploy_web.ps1`
/// (`--dart-define=COREX_BUILD_ID=...`). Vide en développement.
const String _buildIdCompile = String.fromEnvironment('COREX_BUILD_ID');

/// Signale à l'utilisateur qu'une nouvelle version de l'application web est
/// en ligne, et lui permet de l'obtenir en un clic.
///
/// Pourquoi : une application web ne se met jamais à jour toute seule tant que
/// l'onglet reste ouvert. Un poste qui garde COREX ouvert toute la journée
/// continuait de faire tourner l'ancienne version jusqu'à ce qu'on lui demande
/// de vider son cache.
///
/// Fonctionnement : toutes les 5 minutes (et au retour sur l'onglet), on lit
/// `version.json` sur le serveur, jamais depuis un cache, et on compare son
/// `build_number` à l'identifiant compilé dans l'application. S'ils diffèrent,
/// un bandeau apparaît. Le rechargement n'est volontairement PAS automatique :
/// il ferait perdre un formulaire en cours de saisie.
///
/// N'a aucun effet hors navigateur, ni dans un build sans `COREX_BUILD_ID`
/// (développement).
class BandeauMiseAJour extends StatefulWidget {
  final Widget child;

  const BandeauMiseAJour({super.key, required this.child});

  @override
  State<BandeauMiseAJour> createState() => _BandeauMiseAJourState();
}

class _BandeauMiseAJourState extends State<BandeauMiseAJour> with WidgetsBindingObserver {
  static const Duration _intervalle = Duration(minutes: 5);

  Timer? _timer;
  bool _nouvelleVersion = false;

  bool get _actif => kIsWeb && _buildIdCompile.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (!_actif) return;

    WidgetsBinding.instance.addObserver(this);
    // Premier contrôle peu après le démarrage : un onglet resté ouvert pendant
    // un déploiement le saura sans attendre cinq minutes.
    Future.delayed(const Duration(seconds: 15), _verifier);
    _timer = Timer.periodic(_intervalle, (_) => _verifier());
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_actif) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Retour sur l'onglet après une longue absence.
    if (state == AppLifecycleState.resumed) _verifier();
  }

  Future<void> _verifier() async {
    if (_nouvelleVersion || !mounted) return;

    try {
      // Paramètre unique : contourne tout cache intermédiaire.
      final url = Uri.parse('${Uri.base.origin}/version.json?t=${DateTime.now().millisecondsSinceEpoch}');
      final reponse = await http.get(url).timeout(const Duration(seconds: 10));
      if (reponse.statusCode != 200) return;

      final donnees = jsonDecode(reponse.body);
      final serveur = donnees is Map ? donnees['build_number']?.toString() : null;

      if (serveur != null && serveur.isNotEmpty && serveur != _buildIdCompile && mounted) {
        setState(() => _nouvelleVersion = true);
      }
    } catch (_) {
      // Hors ligne ou serveur injoignable : on réessaiera au prochain contrôle.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_actif) return widget.child;

    // Structure identique avec ou sans bandeau : le contenu reste à la même
    // position dans l'arbre, sinon l'apparition du bandeau recréerait toute
    // l'application et ferait perdre la page en cours.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          _nouvelleVersion ? _bandeau() : const SizedBox.shrink(),
          Expanded(child: widget.child),
        ],
      ),
    );
  }

  Widget _bandeau() {
    return Material(
      color: const Color(0xFF2E7D32),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            const Icon(Icons.system_update_alt, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Une nouvelle version de COREX est disponible. '
                'Enregistrez votre travail en cours, puis actualisez.',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
            const SizedBox(width: 12),
            TextButton(
              onPressed: rechargerLaPage,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF2E7D32),
                backgroundColor: Colors.white,
              ),
              child: const Text('Actualiser'),
            ),
          ],
        ),
      ),
    );
  }
}
