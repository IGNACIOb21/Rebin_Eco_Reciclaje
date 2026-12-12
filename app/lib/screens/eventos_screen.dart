import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/evento_app.dart';
import '../repositories/eventos_repository.dart';
import '../widgets/esqueleto.dart';
import '../widgets/estado_pantalla.dart';

/// Eventos publicados por el panel. La inscripción reserva un cupo; no
/// acredita puntos por sí sola.
class EventosScreen extends StatefulWidget {
  final EventosRepository repositorio;

  const EventosScreen({super.key, required this.repositorio});

  @override
  State<EventosScreen> createState() => _EventosScreenState();
}

class _EventosScreenState extends State<EventosScreen> {
  int _pagina = 1;
  int? _inscribiendo;
  late Future<List<EventoApp>> _eventos = widget.repositorio.proximos();

  Future<void> _recargar() async {
    final futuro = widget.repositorio.proximos(pagina: _pagina);
    setState(() => _eventos = futuro);
    try {
      await futuro;
    } catch (_) {
      // FutureBuilder presenta el error y ofrece reintentar.
    }
  }

  void _irPagina(int pagina) {
    setState(() {
      _pagina = pagina;
      _eventos = widget.repositorio.proximos(pagina: pagina);
    });
  }

  Future<void> _inscribirse(EventoApp evento) async {
    if (_inscribiendo != null) return;
    setState(() => _inscribiendo = evento.id);
    try {
      await widget.repositorio.inscribirse(evento.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('¡Inscripción confirmada!')));
    } on PostgrestException catch (e) {
      if (!mounted) return;
      final mensaje = switch (e.message) {
        'evento_sin_cupos' => 'Se agotaron los cupos.',
        'evento_ya_inscrito' => 'Ya estás inscrito en este evento.',
        'evento_ya_iniciado' => 'Este evento ya comenzó.',
        'sesion_requerida' => 'Inicia sesión para inscribirte.',
        _ => 'No pudimos inscribirte. Intenta de nuevo.',
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(mensaje)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No pudimos inscribirte. Intenta de nuevo.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _inscribiendo = null);
        await _recargar(); // Otra persona pudo tomar el último cupo.
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Eventos de reciclaje')),
    body: FutureBuilder<List<EventoApp>>(
      future: _eventos,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done && !snap.hasData) {
          return const EsqueletoLista();
        }
        if (snap.hasError) {
          return Center(
            child: EstadoPantalla(
              icono: Icons.wifi_off_outlined,
              titulo: 'No pudimos cargar los eventos',
              texto: 'Revisa tu conexión e intenta de nuevo.',
              accion: 'Reintentar',
              onAccion: _recargar,
            ),
          );
        }
        final eventos = snap.data ?? const <EventoApp>[];
        return RefreshIndicator(
          onRefresh: _recargar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (eventos.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: EstadoPantalla(
                    icono: Icons.event_outlined,
                    titulo: _pagina == 1
                        ? 'No hay próximos eventos'
                        : 'No hay más eventos',
                    texto: 'Vuelve más tarde o actualiza la lista.',
                  ),
                ),
              for (final evento in eventos)
                _TarjetaEvento(
                  evento: evento,
                  inscribiendo: _inscribiendo == evento.id,
                  bloqueado: _inscribiendo != null,
                  onInscribir: () => _inscribirse(evento),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _pagina > 1
                        ? () => _irPagina(_pagina - 1)
                        : null,
                    child: const Text('Anterior'),
                  ),
                  Text('Página $_pagina'),
                  TextButton(
                    onPressed: eventos.length == 20
                        ? () => _irPagina(_pagina + 1)
                        : null,
                    child: const Text('Siguiente'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _TarjetaEvento extends StatelessWidget {
  final EventoApp evento;
  final bool inscribiendo;
  final bool bloqueado;
  final VoidCallback onInscribir;

  const _TarjetaEvento({
    required this.evento,
    required this.inscribiendo,
    required this.bloqueado,
    required this.onInscribir,
  });

  @override
  Widget build(BuildContext context) {
    final fecha = MaterialLocalizations.of(context)
        .formatMediumDate(evento.inicio);
    final hora = TimeOfDay.fromDateTime(evento.inicio).format(context);
    final disponible = (evento.disponibles ?? 1) > 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(evento.nombre, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              '$fecha · $hora${evento.lugar == null ? '' : ' · ${evento.lugar}'}',
            ),
            if (evento.descripcion?.isNotEmpty ?? false) ...[
              const SizedBox(height: 8),
              Text(evento.descripcion!),
            ],
            const SizedBox(height: 8),
            Text(
              evento.cupos == null
                  ? '${evento.inscritos} inscritos · Sin límite de cupos'
                  : '${evento.disponibles} cupos disponibles de ${evento.cupos}',
            ),
            if (evento.puntosBonificacion > 0)
              Text(
                '${evento.puntosBonificacion} puntos extra sujetos a validar asistencia',
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: evento.inscrito || !disponible || bloqueado
                  ? null
                  : onInscribir,
              child: Text(
                inscribiendo
                    ? 'Inscribiendo…'
                    : evento.inscrito
                    ? 'Ya estás inscrito'
                    : disponible
                    ? 'Inscribirme'
                    : 'Sin cupos',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
