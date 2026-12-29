import 'package:church_presenter/services/background_service.dart';
import 'package:church_presenter/services/image_service.dart';
import 'package:church_presenter/services/presenter_config_service.dart';
import 'package:church_presenter/services/server_service.dart';

/// The real service without opening a port.
class FakeServer extends ServerService {
  FakeServer()
    : super(
        presenterConfig: PresenterConfigService(),
        backgroundService: BackgroundService(),
        imageService: ImageService(),
      );

  bool running = false;
  bool canStart = true;
  int screens = 0;

  @override
  int get connectedClientsCount => screens;

  @override
  bool get isRunning => running;

  @override
  Future<bool> startServer() async {
    running = canStart;
    notifyListeners();
    return running;
  }

  @override
  Future<void> stopServer() async {
    running = false;
    notifyListeners();
  }
}
