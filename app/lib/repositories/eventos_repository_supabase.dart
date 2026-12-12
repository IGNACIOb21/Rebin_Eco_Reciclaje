import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/evento_app.dart';
import '../services/supabase_service.dart';
import 'eventos_repository.dart';

/// Requiere el SQL oficial 21, 25 y 27 de backend/eco_reciclaje.
class EventosRepositorySupabase implements EventosRepository {
  final SupabaseClient _cliente;

  EventosRepositorySupabase({SupabaseClient? cliente})
    : _cliente = cliente ?? SupabaseService.cliente;

  @override
  Future<List<EventoApp>> proximos({int pagina = 1}) async {
    final r = await _cliente.rpc(
      'app_eventos_proximos',
      params: {'p_pagina': pagina, 'p_por_pagina': 20},
    );
    return [
      for (final fila in r as List)
        EventoApp.fromJson(Map<String, dynamic>.from(fila as Map)),
    ];
  }

  @override
  Future<void> inscribirse(int idEvento) async {
    await _cliente.rpc(
      'app_inscribirse_evento',
      params: {'p_id_evento': idEvento},
    );
  }
}
