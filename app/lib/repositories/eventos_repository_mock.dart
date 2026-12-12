import '../models/evento_app.dart';
import 'eventos_repository.dart';

class EventosRepositoryMock implements EventosRepository {
  final Set<int> _inscritos = {};

  @override
  Future<List<EventoApp>> proximos({int pagina = 1}) async {
    if (pagina != 1) return [];
    final inicio = DateTime.now().add(const Duration(days: 7));
    final inscrito = _inscritos.contains(1);
    return [
      EventoApp(
        id: 1,
        nombre: 'Jornada de reciclaje vecinal',
        descripcion: 'Trae tus materiales limpios y separados.',
        lugar: 'Plaza de la comuna',
        inicio: inicio,
        fin: inicio.add(const Duration(hours: 3)),
        cupos: 20,
        inscritos: inscrito ? 1 : 0,
        disponibles: inscrito ? 19 : 20,
        puntosBonificacion: 10,
        inscrito: inscrito,
      ),
    ];
  }

  @override
  Future<void> inscribirse(int idEvento) async {
    if (idEvento != 1) throw StateError('evento_no_encontrado');
    if (!_inscritos.add(idEvento)) throw StateError('evento_ya_inscrito');
  }
}
