import '../models/evento_app.dart';

abstract class EventosRepository {
  Future<List<EventoApp>> proximos({int pagina = 1});
  Future<void> inscribirse(int idEvento);
}
