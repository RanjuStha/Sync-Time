import 'package:flutter/foundation.dart';

enum AppLanguage { english, spanish }

/// Simple translations for the attendance flow.
///
/// Usage:
///   AppStrings.tr('check_in')                       -> "Check In" / "Registrar entrada"
///   AppStrings.tr('hello_name', {'name': 'Ana'})    -> "Hello, Ana" / "Hola, Ana"
///
/// The language is chosen on the language sheet after the PIN and is reset
/// to English when the employee goes back to the PIN screen.
class AppStrings {
  AppStrings._();

  static final ValueNotifier<AppLanguage> language =
  ValueNotifier<AppLanguage>(AppLanguage.english);

  static bool get isSpanish => language.value == AppLanguage.spanish;

  static void setLanguage(AppLanguage value) => language.value = value;

  /// Translated text for [key], with {placeholders} filled from [args].
  /// Falls back to English, then to the key itself.
  static String tr(String key, [Map<String, Object?> args = const {}]) {
    var text = _strings[language.value]?[key] ??
        _strings[AppLanguage.english]![key] ??
        key;
    args.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
    return text;
  }

  // ============================================================
  // DATES
  // ============================================================
  static const _weekdaysEn = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
  ];
  static const _weekdaysEs = [
    'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo',
  ];
  static const _monthsEn = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];
  static const _monthsEs = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
    'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];

  /// "Friday, 27 November 2026" / "viernes, 27 de noviembre de 2026"
  static String longDate(DateTime d) {
    if (isSpanish) {
      return '${_weekdaysEs[d.weekday - 1]}, ${d.day} de '
          '${_monthsEs[d.month - 1]} de ${d.year}';
    }
    return '${_weekdaysEn[d.weekday - 1]}, ${d.day} '
        '${_monthsEn[d.month - 1]} ${d.year}';
  }

  /// "Nov 26" / "26 nov"
  static String shortDate(DateTime d) {
    if (isSpanish) return '${d.day} ${_monthsEs[d.month - 1].substring(0, 3)}';
    return '${_monthsEn[d.month - 1].substring(0, 3)} ${d.day}';
  }

  /// Good Morning / Buenos días, etc.
  static String greeting(DateTime now) {
    if (now.hour < 12) return tr('good_morning');
    if (now.hour < 17) return tr('good_afternoon');
    return tr('good_evening');
  }

  // ============================================================
  // TEXTS
  // ============================================================
  static const Map<AppLanguage, Map<String, String>> _strings = {
    AppLanguage.english: {
      // Attendance page
      'close_page': 'Close This Page',
      'check_in': 'Check In',
      'start_lunch': 'Start Lunch',
      'end_lunch': 'End Lunch',
      'check_out': 'Checkout',
      'action_success': '{action} successful',
      'employee': 'Employee',
      'company_name': 'Company Name',
      'good_morning': 'Good Morning',
      'good_afternoon': 'Good Afternoon',
      'good_evening': 'Good Evening',
      'photo_required': 'A photo is required for {action}.',
      'err_action': 'Could not complete the action. Please try again.',
      'err_status': 'Could not load status. Please try again.',
      'err_invalid_response': 'Invalid response from server.',
      'loading': 'Loading...',
      'department': 'Department',
      'report': 'Report',
      'screenshot_taken': 'Screenshot captured',
      'report_sent': 'Report sent to your administrator',
      'err_report_send': 'Could not send the report. Please try again.',
      'screenshot_admin_note':
      'This screenshot will be sent to your administrator for review. '
          'They will contact you if any further information or action is required.',
      'screenshot_failed': 'Could not take a screenshot. Please try again.',
      'select_department': 'Select Department',
      'retry': 'Retry',

      // Lunch not over
      'lunch_not_over_title': 'Lunch Not Over',
      'lunch_min_message':
      'The minimum lunch break is {min} minutes. You can end your lunch once it is complete.',
      'lunch_not_over_short': 'Your lunch time is not over yet.',
      'lunch_not_over_msg': 'Your lunch time is not over. Try again after {time}.',
      'try_again_in': 'Try again in',
      'duration_min_sec': '{min} min {sec} sec',
      'duration_sec': '{sec} sec',
      'ok': 'OK',

      // Comment card + sheet
      'hello_name': 'Hello, {name}',
      'comment_question': 'Have any comments for attendance?',
      'your_comment': 'Your comment: "{comment}"',
      'add_your_comment': 'Add Your Comment',
      'edit_your_comment': 'Edit Your Comment',
      'comment_added': 'Comment added successfully',
      'comment_title': 'Add Attendance Comment',
      'comment_message': 'Please enter your comments for attendance entry',
      'comment_hint': 'Your Comment',
      'no_not_now': 'No, Not Now',
      'add_comment': 'Add Comment',
      'err_comment_empty': 'Please enter a comment.',
      'err_no_attendance': 'No attendance record found. Please check in first.',
      'err_comment_save': 'Could not save your comment. Please try again.',

      // Timeclock confirmation
      'timeclock_title': 'Timeclock Confirmation',
      'timeclock_subtitle': 'Please review and verify the attendance changes below.',
      'timeclock_modified':
      'Your attendance for {date} has been modified. Please review the changes.',
      'col_status': 'ATTENDANCE STATUS',
      'col_original': 'ORIGINAL ENTRY',
      'col_updated': 'UPDATED ENTRY',
      'total_hours': 'Total Working Hours: ',
      'timeclock_confirm': 'Do you confirm & accept these changes?',
      'deny_changes': 'Deny Changes',
      'accept_changes': 'Accept Changes',
      'changes_accepted': 'Changes accepted',
      'changes_denied': 'Changes denied',
      'tc_check_in': 'Check In',
      'tc_lunch_in': 'Lunch In',
      'tc_lunch_out': 'Lunch Out',
      'tc_check_out': 'Check Out',
      'attendance': 'Attendance',
      'err_timeclock_load': 'Could not load attendance changes.',
      'err_timeclock_send': 'Could not send your answer. Please try again.',

      // Camera
      'no_camera': 'No camera found on this device.',
      'camera_denied': 'Camera permission denied. Please allow camera access in settings.',
      'camera_error_code': 'Could not open the camera ({code}).',
      'camera_error': 'Could not open the camera.',
      'capture_failed': 'Could not capture the photo. Try again.',
      'retake': 'Retake',
      'use_photo': 'Use Photo',
    },
    AppLanguage.spanish: {
      // Attendance page
      'close_page': 'Cerrar esta página',
      'check_in': 'Registrar entrada',
      'start_lunch': 'Iniciar almuerzo',
      'end_lunch': 'Terminar almuerzo',
      'check_out': 'Registrar salida',
      'action_success': '{action}: realizado con éxito',
      'employee': 'Empleado',
      'company_name': 'Nombre de la empresa',
      'good_morning': 'Buenos días',
      'good_afternoon': 'Buenas tardes',
      'good_evening': 'Buenas noches',
      'photo_required': 'Se requiere una foto para {action}.',
      'err_action': 'No se pudo completar la acción. Inténtelo de nuevo.',
      'err_status': 'No se pudo cargar el estado. Inténtelo de nuevo.',
      'err_invalid_response': 'Respuesta no válida del servidor.',
      'loading': 'Cargando...',
      'department': 'Departamento',
      'report': 'Reportar',
      'screenshot_taken': 'Captura de pantalla tomada',
      'report_sent': 'Reporte enviado a su administrador',
      'err_report_send': 'No se pudo enviar el reporte. Inténtelo de nuevo.',
      'screenshot_admin_note':
      'Esta captura de pantalla se enviará a su administrador para su revisión. '
          'Se comunicará con usted si se requiere más información o alguna acción adicional.',
      'screenshot_failed': 'No se pudo tomar la captura de pantalla. Inténtelo de nuevo.',
      'select_department': 'Seleccione el departamento',
      'retry': 'Reintentar',

      // Lunch not over
      'lunch_not_over_title': 'El almuerzo no ha terminado',
      'lunch_min_message':
      'El descanso mínimo de almuerzo es de {min} minutos. Podrá terminar su almuerzo cuando se cumpla.',
      'lunch_not_over_short': 'Su tiempo de almuerzo aún no ha terminado.',
      'lunch_not_over_msg':
      'Su tiempo de almuerzo no ha terminado. Inténtelo de nuevo en {time}.',
      'try_again_in': 'Inténtelo de nuevo en',
      'duration_min_sec': '{min} min {sec} seg',
      'duration_sec': '{sec} seg',
      'ok': 'Aceptar',

      // Comment card + sheet
      'hello_name': 'Hola, {name}',
      'comment_question': '¿Tiene algún comentario sobre su asistencia?',
      'your_comment': 'Su comentario: "{comment}"',
      'add_your_comment': 'Agregar comentario',
      'edit_your_comment': 'Editar comentario',
      'comment_added': 'Comentario agregado correctamente',
      'comment_title': 'Agregar comentario de asistencia',
      'comment_message': 'Ingrese sus comentarios para el registro de asistencia',
      'comment_hint': 'Su comentario',
      'no_not_now': 'No, ahora no',
      'add_comment': 'Agregar comentario',
      'err_comment_empty': 'Ingrese un comentario.',
      'err_no_attendance':
      'No se encontró un registro de asistencia. Primero registre su entrada.',
      'err_comment_save': 'No se pudo guardar su comentario. Inténtelo de nuevo.',

      // Timeclock confirmation
      'timeclock_title': 'Confirmación de registro de horas',
      'timeclock_subtitle': 'Revise y verifique los siguientes cambios en su asistencia.',
      'timeclock_modified':
      'Su asistencia del {date} ha sido modificada. Revise los cambios.',
      'col_status': 'ESTADO DE ASISTENCIA',
      'col_original': 'REGISTRO ORIGINAL',
      'col_updated': 'REGISTRO ACTUALIZADO',
      'total_hours': 'Total de horas trabajadas: ',
      'timeclock_confirm': '¿Confirma y acepta estos cambios?',
      'deny_changes': 'Rechazar cambios',
      'accept_changes': 'Aceptar cambios',
      'changes_accepted': 'Cambios aceptados',
      'changes_denied': 'Cambios rechazados',
      'tc_check_in': 'Entrada',
      'tc_lunch_in': 'Inicio de almuerzo',
      'tc_lunch_out': 'Fin de almuerzo',
      'tc_check_out': 'Salida',
      'attendance': 'Asistencia',
      'err_timeclock_load': 'No se pudieron cargar los cambios de asistencia.',
      'err_timeclock_send': 'No se pudo enviar su respuesta. Inténtelo de nuevo.',

      // Camera
      'no_camera': 'No se encontró ninguna cámara en este dispositivo.',
      'camera_denied':
      'Permiso de cámara denegado. Permita el acceso a la cámara en la configuración.',
      'camera_error_code': 'No se pudo abrir la cámara ({code}).',
      'camera_error': 'No se pudo abrir la cámara.',
      'capture_failed': 'No se pudo tomar la foto. Inténtelo de nuevo.',
      'retake': 'Repetir',
      'use_photo': 'Usar foto',
    },
  };
}