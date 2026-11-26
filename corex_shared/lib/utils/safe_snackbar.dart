import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Affiche un snackbar GetX uniquement si un Overlay est disponible.
///
/// Pourquoi ce helper plutôt que `Get.snackbar` directement :
/// quand `Get.snackbar` est appelé alors qu'aucun Overlay n'est accessible
/// (démarrage de l'application, fermeture d'une route, écran en cours de
/// construction), GetX 4.6 lève « No Overlay widget found » puis garde
/// `Get.isSnackbarOpen == true` **pour le reste de la session**. Or
/// `Get.back()` commence par :
///
/// ```dart
/// if (isSnackbarOpen && !closeOverlays) { closeCurrentSnackbar(); return; }
/// ```
///
/// Autrement dit, un seul snackbar raté suffit à bloquer définitivement toutes
/// les fermetures de routes de l'application (boîtes de dialogue, retours
/// arrière), avec en prime un `LateInitializationError: _controller`.
///
/// On vérifie donc l'Overlay avant d'appeler GetX : si rien n'est disponible,
/// le message est simplement ignoré plutôt que de casser la navigation.
void safeSnackbar(
  String title,
  String message, {
  Color? backgroundColor,
  Color? colorText,
  Duration duration = const Duration(seconds: 3),
  SnackPosition? snackPosition,
  Widget? icon,
  EdgeInsets? margin,
}) {
  try {
    // Contexte de navigation GetX disponible ?
    final context = Get.overlayContext;
    if (context == null) return;

    // Overlay réellement monté ?
    if (Overlay.maybeOf(context) == null) return;

    Get.snackbar(
      title,
      message,
      backgroundColor: backgroundColor,
      colorText: colorText,
      duration: duration,
      // Valeurs par defaut identiques a celles de Get.snackbar pour ne rien
      // changer a l'apparence des messages existants.
      snackPosition: snackPosition ?? SnackPosition.TOP,
      icon: icon,
      margin: margin ?? const EdgeInsets.all(0),
    );
  } catch (_) {
    // Overlay indisponible : on n'affiche rien plutôt que de casser la
    // navigation de toute l'application.
  }
}
