import 'dart:async';
import 'dart:html'; // Import for accessing document object
import 'package:flutter/services.dart'; // Import for SystemChrome
import 'package:flutter/foundation.dart' show kIsWeb; // Import for kIsWeb
import 'package:flutter/material.dart';
import 'package:quiz/google_sheets_api.dart';
import 'package:quiz/result_screen.dart';
import 'package:js/js.dart'; // Import for JS interop

@JS('requestFullscreen')
external void _requestFullscreen();

@JS('exitFullscreen')
external void _exitFullscreen();

@JS('setupFullscreenChangeListener')
external void _setupFullscreenChangeListener(Function callback);

@JS('removeFullscreenChangeListener')
external void _removeFullscreenChangeListener(Function callback);

class Question {
  final String questionText;
  final List<String> options;
  final String correctAnswer;
  final String type; // New property for question type

  Question({
    required this.questionText,
    required this.options,
    required this.correctAnswer,
    required this.type,
  });
}

class QuizScreen extends StatefulWidget {
  final String username;
  const QuizScreen({super.key, required this.username});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  int _currentQuestionIndex = 0;
  List<Question> _questions = [];
  bool _isLoading = true;
  bool _hasError = false;
  late List<String?> _userAnswers;

  Timer? _timer;
  int _timeLeft = 30;
  bool _isFullscreenActive = false; // Flag to track full screen status

  @override
  void initState() {
    super.initState();
    // Enable full-screen mode
    if (!kIsWeb) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      // For web, request fullscreen via JS interop
      _requestFullscreen();
      _isFullscreenActive = true;
      // Setup listener for fullscreen change
      _setupFullscreenChangeListener(allowInterop(_onFullscreenChange));
    }
    _loadQuestions();
  }

  @override
  void dispose() {
    _timer?.cancel();
    // Revert to default system UI mode when leaving the screen
    if (!kIsWeb) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } else {
      // For web, exit fullscreen via JS interop
      _exitFullscreen();
      _removeFullscreenChangeListener(allowInterop(_onFullscreenChange));
    }
    super.dispose();
  }

  void _onFullscreenChange() {
    if (!kIsWeb || !_isFullscreenActive) return;

    // Check if fullscreen is no longer active
    if (document.fullscreenElement == null) {
      _isFullscreenActive = false; // Prevent multiple submissions
      _submitQuiz();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    final currentQuestionType = _questions[_currentQuestionIndex].type;
    int initialTime = 0;
    if (currentQuestionType == 'MCQ') {
      initialTime = 30;
    } else if (currentQuestionType == 'Display') {
      initialTime = 120; // 2 minutes
    }
    setState(() {
      _timeLeft = initialTime;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        if (_timeLeft > 0) {
          _timeLeft--;
        } else {
          _answerQuestion(null);
        }
      });
    });
  }

  Future<void> _loadQuestions() async {
    final questionsData = await GoogleSheetsApi.getQuestions();
    if (questionsData != null) {
      _questions = questionsData.map((row) {
        final questionType = row['Type'] ?? 'MCQ'; // Default to MCQ if type is not specified
        final questionText = row['Question'] ?? '';
        final correctAnswer = row['Answer'] ?? '';
        List<String> options = [];

        if (questionType == 'MCQ') {
          options = [
            row['Option1'] ?? '',
            row['Option2'] ?? '',
            row['Option3'] ?? '',
            correctAnswer,
          ]..shuffle();
        }
        return Question(
          questionText: questionText,
          options: options,
          correctAnswer: correctAnswer,
          type: questionType,
        );
      }).toList();
      if (_questions.isEmpty) {
        setState(() {
          _hasError = true;
          _isLoading = false;
        });
        return;
      }
      _userAnswers = List.filled(_questions.length, null);
      setState(() {
        _isLoading = false;
        _startTimer();
      });
    } else {
      setState(() {
        _hasError = true;
        _isLoading = false;
      });
    }
  }



  Future<void> _submitQuiz() async {
    _timer?.cancel();
    int score = 0;
    for (int i = 0; i < _questions.length; i++) {
      if (_userAnswers[i] == _questions[i].correctAnswer) {
        score++;
      }
    }
    await GoogleSheetsApi.updateScore(widget.username, score);
    await GoogleSheetsApi.updateUserStatus(widget.username, 'completed');

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => const ResultScreen(message: 'Submitted successfully.'),
      ),
    );
  }

  void _answerQuestion(String? answer) {
    if (_questions.isEmpty) return;

    final currentQuestionType = _questions[_currentQuestionIndex].type;

    if (currentQuestionType == 'MCQ' && answer != null) {
      _userAnswers[_currentQuestionIndex] = answer;
    }

    if (_currentQuestionIndex < _questions.length - 1) {
      setState(() {
        _currentQuestionIndex++;
        _startTimer();
      });
    } else {
      _submitQuiz();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_hasError || _questions.isEmpty) {
      return const Scaffold(
        body: Center(
          child: Text('No questions found or an error occurred.'),
        ),
      );
    }

    final currentQuestion = _questions[_currentQuestionIndex];
    final isLastQuestion = _currentQuestionIndex == _questions.length - 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Quiz'),
      ),
      body: _isLoading
          ? Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(Theme.of(context).colorScheme.primary),
        ),
      )
          : _hasError || _questions.isEmpty
          ? Center(
        child: Text(
          _hasError ? 'Failed to load questions.' : 'No questions found.',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Theme.of(context).colorScheme.error,
          ),
        ),
      )
          : Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Question ${_currentQuestionIndex + 1}/${_questions.length}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                Text(
                  'Time Left: $_timeLeft s',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: _timeLeft < 10 ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.secondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20.0),
            LinearProgressIndicator(
              value: (_currentQuestionIndex + 1) / _questions.length,
              minHeight: 10,
              backgroundColor: Theme.of(context).colorScheme.primary.withOpacity(0.2),
              valueColor: AlwaysStoppedAnimation<Color>(Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(height: 30.0),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    currentQuestion.questionText,
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 40.0),
                  if (currentQuestion.type == 'MCQ')
                    ...currentQuestion.options.map((option) {
                      final isSelected = _userAnswers[_currentQuestionIndex] == option;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => _answerQuestion(option),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isSelected
                                  ? Theme.of(context).colorScheme.secondary
                                  : Theme.of(context).colorScheme.primary, // Use primary color for default
                              foregroundColor: isSelected
                                  ? Theme.of(context).colorScheme.onSecondary
                                  : Theme.of(context).colorScheme.onPrimary, // Use onPrimary for default
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: isSelected ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2) : BorderSide.none,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                            child: Text(option, style: Theme.of(context).textTheme.labelLarge),
                          ),
                        ),
                      );
                    }).toList(),
                  const SizedBox(height: 20.0),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => _answerQuestion(null), // Skip button
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.tertiary,
                        foregroundColor: Theme.of(context).colorScheme.onTertiary,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text('Skip Question', style: Theme.of(context).textTheme.labelLarge),
                    ),
                  ),
                  if (isLastQuestion) ...[
                    const SizedBox(height: 20.0),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _submitQuiz,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text('Submit Quiz', style: Theme.of(context).textTheme.labelLarge),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
