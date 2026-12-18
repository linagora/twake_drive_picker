sealed class DriveMoveOutcome {
  const DriveMoveOutcome();
}

final class DriveMoved extends DriveMoveOutcome {
  const DriveMoved({
    required this.name,
    required this.path,
    required this.count,
  });

  final String name;
  final String path;
  final int count;
}

final class DriveMoveCancelled extends DriveMoveOutcome {
  const DriveMoveCancelled();
}

final class DriveMoveFailed extends DriveMoveOutcome {
  const DriveMoveFailed();
}

final class DriveMoveUnknown extends DriveMoveFailed {
  const DriveMoveUnknown();
}
