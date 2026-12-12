import '../services/supabase_service.dart';
import 'eventos_repository.dart';
import 'eventos_repository_mock.dart';
import 'eventos_repository_supabase.dart';

EventosRepository eventosPorDefecto() => SupabaseService.disponible
    ? EventosRepositorySupabase()
    : EventosRepositoryMock();
