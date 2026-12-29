/// Runs a search on every letter typed, without letting them pile up: while one
/// is running, any number of further calls make it run just once more.
class LatestOnly {
  bool _isRunning = false;
  bool _runAgain = false;

  Future<void> run(Future<void> Function() search) async {
    _runAgain = true;
    if (_isRunning) return;
    _isRunning = true;
    try {
      while (_runAgain) {
        _runAgain = false;
        await search();
      }
    } finally {
      _isRunning = false;
    }
  }
}
