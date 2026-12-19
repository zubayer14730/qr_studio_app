import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MiniGamePage extends StatefulWidget {
  const MiniGamePage({super.key});

  @override
  State<MiniGamePage> createState() => _MiniGamePageState();
}

class _MiniGamePageState extends State<MiniGamePage> {
  static const String _solvedCountKey = 'path_flow_solved_count';
  final Random _random = Random();

  int _level = 1;
  int _solvedTotal = 0;
  bool _isLevelComplete = false;
  String _feedbackText = '';

  List<int> _solutionPath = [];
  Map<int, int> _checkpoints = {}; // cellIndex -> number (1..maxNum)
  List<int> _userPath = [];

  int get _gridSize {
    if (_level <= 2) return 4; // 16 tiles (easy start)
    if (_level <= 5) return 5; // 25 tiles (medium)
    return 6; // 36 tiles (challenging)
  }

  int get _maxNumber {
    if (_level == 1) return 5;
    if (_level == 2) return 6;
    if (_level == 3) return 7;
    if (_level == 4) return 8;
    if (_level == 5) return 9;
    return 10;
  }

  int get _currentCheckpoint {
    int highest = 0;
    for (final cell in _userPath) {
      final num = _checkpoints[cell];
      if (num != null && num > highest) {
        highest = num;
      }
    }
    return highest;
  }

  @override
  void initState() {
    super.initState();
    _loadStats();
    _generateLevel();
  }

  Future<void> _loadStats() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _solvedTotal = prefs.getInt(_solvedCountKey) ?? 0;
    });
  }

  Future<void> _saveStats(int solved) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_solvedCountKey, solved);
  }

  void _generateLevel() {
    final int n = _gridSize;
    final int total = n * n;
    final int maxNum = _maxNumber;

    final List<int> path = _buildHamiltonianPath(n);
    final Map<int, int> nodes = {};

    nodes[path.first] = 1;
    nodes[path.last] = maxNum;

    final int interiorCount = maxNum - 2;
    if (interiorCount > 0) {
      final double step = (total - 2) / (interiorCount + 1);
      int prevIdx = 0;
      for (int k = 1; k <= interiorCount; k++) {
        final int maxAllowed = total - 1 - (interiorCount - k + 1);
        final int targetIdx = (step * k).round().clamp(prevIdx + 1, maxAllowed);
        nodes[path[targetIdx]] = k + 1;
        prevIdx = targetIdx;
      }
    }

    setState(() {
      _solutionPath = path;
      _checkpoints = nodes;
      _userPath = [path.first]; // Auto-start from cell #1
      _isLevelComplete = false;
      _feedbackText = '';
    });
  }

  // Generate a solvable full-grid path
  List<int> _buildHamiltonianPath(int n) {
    final int total = n * n;
    for (int attempt = 0; attempt < 30; attempt++) {
      final int start = _random.nextInt(total);
      final List<int> path = [start];
      final Set<int> visited = {start};

      if (_dfsWarnsdorff(n, start, path, visited)) {
        return path;
      }
    }

    // Fallback snake pattern
    final List<int> fallback = [];
    for (int r = 0; r < n; r++) {
      if (r.isEven) {
        for (int c = 0; c < n; c++) {
          fallback.add(r * n + c);
        }
      } else {
        for (int c = n - 1; c >= 0; c--) {
          fallback.add(r * n + c);
        }
      }
    }
    return _random.nextBool() ? fallback.reversed.toList() : fallback;
  }

  bool _dfsWarnsdorff(int n, int current, List<int> path, Set<int> visited) {
    if (path.length == n * n) return true;

    final List<int> neighbors = _unvisitedNeighbors(n, current, visited);
    if (neighbors.isEmpty) return false;

    neighbors.shuffle(_random);
    neighbors.sort(
          (a, b) => _unvisitedNeighbors(n, a, visited)
          .length
          .compareTo(_unvisitedNeighbors(n, b, visited).length),
    );

    for (final next in neighbors) {
      visited.add(next);
      path.add(next);
      if (_dfsWarnsdorff(n, next, path, visited)) return true;
      path.removeLast();
      visited.remove(next);
    }
    return false;
  }

  List<int> _unvisitedNeighbors(int n, int index, Set<int> visited) {
    final int r = index ~/ n;
    final int c = index % n;
    final List<int> result = [];

    const dirs = [
      [-1, 0],
      [1, 0],
      [0, -1],
      [0, 1],
    ];

    for (final d in dirs) {
      final int nr = r + d[0];
      final int nc = c + d[1];
      if (nr >= 0 && nr < n && nc >= 0 && nc < n) {
        final int ni = nr * n + nc;
        if (!visited.contains(ni)) {
          result.add(ni);
        }
      }
    }
    return result;
  }

  bool _isAdjacent(int a, int b) {
    final int n = _gridSize;
    final int r1 = a ~/ n, c1 = a % n;
    final int r2 = b ~/ n, c2 = b % n;
    return (r1 - r2).abs() + (c1 - c2).abs() == 1;
  }

  int? _hitTestCell(Offset localPos, double boardSize) {
    const double pad = 12.0;
    final double innerSize = boardSize - (pad * 2);
    if (innerSize <= 0) return null;

    final double cellSize = innerSize / _gridSize;
    final double x = localPos.dx - pad;
    final double y = localPos.dy - pad;

    if (x < 0 || y < 0 || x >= innerSize || y >= innerSize) return null;

    final int col = x ~/ cellSize;
    final int row = y ~/ cellSize;

    // Check distance from cell center to avoid unintended corner taps
    final double centerX = (col + 0.5) * cellSize;
    final double centerY = (row + 0.5) * cellSize;
    final double dist = sqrt(pow(x - centerX, 2) + pow(y - centerY, 2));

    if (dist > cellSize * 0.48) return null;
    return row * _gridSize + col;
  }

  void _handleTouch(Offset localPos, double boardSize, {required bool isTap}) {
    if (_isLevelComplete) return;

    final int? cell = _hitTestCell(localPos, boardSize);
    if (cell == null) return;

    // Backtrack directly to an earlier cell on tap
    if (isTap && _userPath.contains(cell)) {
      final int existingIdx = _userPath.indexOf(cell);
      if (existingIdx < _userPath.length - 1) {
        HapticFeedback.selectionClick();
        setState(() {
          _userPath = _userPath.sublist(0, existingIdx + 1);
          _feedbackText = '';
        });
      }
      return;
    }

    if (_userPath.isEmpty) {
      if (_checkpoints[cell] == 1) {
        setState(() => _userPath = [cell]);
      }
      return;
    }

    final int lastCell = _userPath.last;
    if (cell == lastCell) return;

    // Dragging back onto the previous cell undoes the last step
    if (_userPath.length >= 2 && cell == _userPath[_userPath.length - 2]) {
      HapticFeedback.selectionClick();
      setState(() {
        _userPath.removeLast();
        _feedbackText = '';
      });
      return;
    }

    // Move forward to an adjacent unvisited cell
    if (!_userPath.contains(cell) && _isAdjacent(lastCell, cell)) {
      final int? targetNum = _checkpoints[cell];
      final int expectedNext = _currentCheckpoint + 1;

      if (targetNum != null && targetNum != expectedNext) {
        setState(() {
          _feedbackText = 'Reach #$expectedNext before #$targetNum';
        });
        return;
      }

      HapticFeedback.selectionClick();
      setState(() {
        _userPath.add(cell);
        _feedbackText = '';
      });

      _checkCompletion();
    }
  }

  void _checkCompletion() {
    final int totalCells = _gridSize * _gridSize;
    final int lastCell = _userPath.last;

    if (_checkpoints[lastCell] == _maxNumber) {
      if (_userPath.length == totalCells) {
        HapticFeedback.mediumImpact();
        final int updatedSolved = _solvedTotal + 1;
        setState(() {
          _isLevelComplete = true;
          _solvedTotal = updatedSolved;
          _feedbackText = 'Puzzle Solved! Loading next...';
        });
        _saveStats(updatedSolved);

        Timer(const Duration(milliseconds: 950), () {
          if (!mounted) return;
          setState(() => _level++);
          _generateLevel();
        });
      } else {
        setState(() {
          _feedbackText =
          'Fill all $totalCells tiles (${_userPath.length}/$totalCells). Drag back to adjust.';
        });
      }
    }
  }

  void _resetCurrentPath() {
    if (_isLevelComplete) return;
    HapticFeedback.lightImpact();
    setState(() {
      _userPath = [_solutionPath.first];
      _feedbackText = '';
    });
  }

  void _applyHint() {
    if (_isLevelComplete || _solutionPath.isEmpty) return;

    // Find how far the user's path matches the solution, then reveal the next cell
    int matchLen = 0;
    while (matchLen < _userPath.length &&
        matchLen < _solutionPath.length &&
        _userPath[matchLen] == _solutionPath[matchLen]) {
      matchLen++;
    }

    if (matchLen < _solutionPath.length) {
      HapticFeedback.lightImpact();
      setState(() {
        _userPath = _solutionPath.sublist(0, matchLen + 1);
        _feedbackText = 'Hint applied';
      });
      _checkCompletion();
    }
  }

  @override
  Widget build(BuildContext context) {
    final int totalCells = _gridSize * _gridSize;
    final int nextTarget = min(_currentCheckpoint + 1, _maxNumber);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text(
          'Path Flow',
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF0B1021),
                  Color(0xFF131C38),
                  Color(0xFF080C18),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // 1. Glass status bar (light gradient, no blur)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0x21FFFFFF),
                          Color(0x0DFFFFFF),
                        ],
                      ),
                      border: Border.all(color: const Color(0x2EFFFFFF)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _StatInfo(
                          label: 'LEVEL',
                          value: '$_level',
                          accent: const Color(0xFFF59E0B),
                        ),
                        _StatInfo(
                          label: 'TILES',
                          value: '${_userPath.length}/$totalCells',
                          accent: const Color(0xFF2DD4BF),
                        ),
                        _StatInfo(
                          label: 'NEXT',
                          value: '#$nextTarget',
                        ),
                        _StatInfo(
                          label: 'SOLVED',
                          value: '$_solvedTotal',
                        ),
                      ],
                    ),
                  ),

                  // 2. Instruction banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x14FFFFFF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _isLevelComplete
                            ? const Color(0x662DD4BF)
                            : const Color(0x26FFFFFF),
                      ),
                    ),
                    child: Text(
                      _feedbackText.isNotEmpty
                          ? _feedbackText
                          : 'Draw a line from 1 to $_maxNumber filling every square',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _isLevelComplete
                            ? const Color(0xFF2DD4BF)
                            : (_feedbackText.isNotEmpty
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFFCBD5E1)),
                      ),
                    ),
                  ),

                  // 3. Interactive grid board (light gradient, no blur)
                  AspectRatio(
                    aspectRatio: 1,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final double boardSize = constraints.maxWidth;
                        return GestureDetector(
                          onTapDown: (details) => _handleTouch(
                            details.localPosition,
                            boardSize,
                            isTap: true,
                          ),
                          onPanStart: (details) => _handleTouch(
                            details.localPosition,
                            boardSize,
                            isTap: false,
                          ),
                          onPanUpdate: (details) => _handleTouch(
                            details.localPosition,
                            boardSize,
                            isTap: false,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color(0x1FFFFFFF),
                                  Color(0x0CFFFFFF),
                                ],
                              ),
                              border: Border.all(
                                color: _isLevelComplete
                                    ? const Color(0xFF2DD4BF)
                                    : const Color(0x33FFFFFF),
                                width: 1.5,
                              ),
                            ),
                            child: CustomPaint(
                              size: Size(boardSize, boardSize),
                              painter: _PathGridPainter(
                                gridSize: _gridSize,
                                checkpoints: _checkpoints,
                                userPath: _userPath,
                                nextTarget: nextTarget,
                                isComplete: _isLevelComplete,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // 4. Reset and Hint buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _resetCurrentPath,
                          icon: const Icon(Icons.refresh_rounded, size: 19),
                          label: const Text('Clear Line'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: const Color(0x14FFFFFF),
                            side: const BorderSide(color: Color(0x33FFFFFF)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _applyHint,
                          icon: const Icon(
                            Icons.lightbulb_outline_rounded,
                            size: 19,
                          ),
                          label: const Text(
                            'Next Step Hint',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF59E0B),
                            foregroundColor: const Color(0xFF0B1021),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PathGridPainter extends CustomPainter {
  final int gridSize;
  final Map<int, int> checkpoints;
  final List<int> userPath;
  final int nextTarget;
  final bool isComplete;

  _PathGridPainter({
    required this.gridSize,
    required this.checkpoints,
    required this.userPath,
    required this.nextTarget,
    required this.isComplete,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double pad = 12.0;
    final double innerSize = size.width - (pad * 2);
    final double cellSize = innerSize / gridSize;
    final double gap = gridSize >= 6 ? 5.0 : 7.0;

    final Color activeColor =
    isComplete ? const Color(0xFF2DD4BF) : const Color(0xFFF59E0B);

    // 1. Draw each grid tile
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c < gridSize; c++) {
        final int idx = r * gridSize + c;
        final bool visited = userPath.contains(idx);

        final rect = Rect.fromLTWH(
          pad + c * cellSize + gap / 2,
          pad + r * cellSize + gap / 2,
          cellSize - gap,
          cellSize - gap,
        );
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));

        canvas.drawRRect(
          rrect,
          Paint()
            ..color = visited
                ? activeColor.withValues(alpha: 0.20)
                : const Color(0x4D0B1021),
        );

        canvas.drawRRect(
          rrect,
          Paint()
            ..color = visited
                ? activeColor.withValues(alpha: 0.65)
                : const Color(0x24FFFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    }

    // 2. Draw the connected path line
    if (userPath.length >= 2) {
      final Path linePath = Path();
      for (int i = 0; i < userPath.length; i++) {
        final int idx = userPath[i];
        final double cx = pad + ((idx % gridSize) + 0.5) * cellSize;
        final double cy = pad + ((idx ~/ gridSize) + 0.5) * cellSize;
        if (i == 0) {
          linePath.moveTo(cx, cy);
        } else {
          linePath.lineTo(cx, cy);
        }
      }

      // Soft glow line
      canvas.drawPath(
        linePath,
        Paint()
          ..color = activeColor.withValues(alpha: 0.35)
          ..strokeWidth = cellSize * 0.36
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );

      // Core solid line
      canvas.drawPath(
        linePath,
        Paint()
          ..color = activeColor
          ..strokeWidth = cellSize * 0.18
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 3. Draw checkpoint nodes and numbers
    checkpoints.forEach((cellIdx, number) {
      final double cx = pad + ((cellIdx % gridSize) + 0.5) * cellSize;
      final double cy = pad + ((cellIdx ~/ gridSize) + 0.5) * cellSize;
      final double radius = cellSize * 0.28;

      final bool isVisited = userPath.contains(cellIdx);
      final bool isNext = number == nextTarget && !isComplete;

      canvas.drawCircle(
        Offset(cx, cy),
        radius,
        Paint()..color = isVisited ? activeColor : const Color(0xFF16213E),
      );

      canvas.drawCircle(
        Offset(cx, cy),
        radius,
        Paint()
          ..color = isVisited
              ? Colors.white
              : (isNext ? const Color(0xFFF59E0B) : const Color(0x66FFFFFF))
          ..style = PaintingStyle.stroke
          ..strokeWidth = isNext ? 2.2 : 1.5,
      );

      final textPainter = TextPainter(
        text: TextSpan(
          text: '$number',
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontSize: cellSize * 0.27,
            fontWeight: FontWeight.w700,
            color: isVisited ? const Color(0xFF0B1021) : Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      textPainter.paint(
        canvas,
        Offset(cx - textPainter.width / 2, cy - textPainter.height / 2),
      );
    });
  }

  @override
  bool shouldRepaint(covariant _PathGridPainter oldDelegate) => true;
}

class _StatInfo extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;

  const _StatInfo({
    required this.label,
    required this.value,
    this.accent = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            letterSpacing: 0.9,
            color: Color(0xFF94A3B8),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            color: accent,
          ),
        ),
      ],
    );
  }
}