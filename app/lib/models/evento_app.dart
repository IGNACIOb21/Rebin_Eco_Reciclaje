/// Evento futuro de la API de Comunidad. Inscribirse no acredita puntos:
/// la bonificación requiere validar asistencia por separado.
class EventoApp {
  final int id;
  final String nombre;
  final String? descripcion;
  final String? lugar;
  final DateTime inicio;
  final DateTime fin;
  final int? cupos;
  final int inscritos;
  final int? disponibles;
  final int puntosBonificacion;
  final bool inscrito;

  const EventoApp({
    required this.id,
    required this.nombre,
    required this.descripcion,
    required this.lugar,
    required this.inicio,
    required this.fin,
    required this.cupos,
    required this.inscritos,
    required this.disponibles,
    required this.puntosBonificacion,
    required this.inscrito,
  });

  factory EventoApp.fromJson(Map<String, dynamic> j) => EventoApp(
    id: (j['id_evento'] as num).toInt(),
    nombre: j['nombre'] as String,
    descripcion: j['descripcion'] as String?,
    lugar: j['lugar'] as String?,
    inicio: DateTime.parse(j['fecha_inicio'] as String).toLocal(),
    fin: DateTime.parse(j['fecha_fin'] as String).toLocal(),
    cupos: (j['cupos'] as num?)?.toInt(),
    inscritos: (j['inscritos'] as num).toInt(),
    disponibles: (j['cupos_disponibles'] as num?)?.toInt(),
    puntosBonificacion: (j['puntos_bonificacion'] as num?)?.toInt() ?? 0,
    inscrito: j['inscrito'] as bool,
  );
}
