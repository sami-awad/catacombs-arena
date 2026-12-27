/// Live control state written by the touch overlay and read by the game loop.
class ControlState {
  double moveX = 0;
  double moveY = 0;
  double aimX = 1;
  double aimY = 0;
  bool fire = false;
  bool jet = false;
  bool jump = false;
  int jumpUntilMs = 0;

  void pressJump() {
    jumpUntilMs = DateTime.now().millisecondsSinceEpoch + 140;
  }

  void refresh() {
    jump = DateTime.now().millisecondsSinceEpoch < jumpUntilMs;
  }

  void clear() {
    moveX = 0;
    moveY = 0;
    fire = false;
    jet = false;
    jump = false;
    jumpUntilMs = 0;
  }
}
