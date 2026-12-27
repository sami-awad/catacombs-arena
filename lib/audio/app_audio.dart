import 'audio_backend.dart';
import 'sound_engine.dart';

/// One sound engine for the whole app: menus and the match share it, so the
/// audio pools are created once and the mute setting carries across screens.
final SoundEngine appAudio = SoundEngine(FlameAudioBackend());
