import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/audio_services.dart';
import '../../services/flashcard_repository.dart';
import '../../services/supabase_sync_service.dart';

class AiFlashcardsScreen extends StatefulWidget {
  const AiFlashcardsScreen({
    super.key,
    required this.categories,
    required this.repository,
    this.initialCategory,
    this.apiService,
    this.ttsService,
  });

  final List<FlashcardCategory> categories;
  final FlashcardRepository repository;
  final FlashcardCategory? initialCategory;
  final ApiService? apiService;
  final EnglishTtsService? ttsService;

  @override
  State<AiFlashcardsScreen> createState() => _AiFlashcardsScreenState();
}

class _AiFlashcardsScreenState extends State<AiFlashcardsScreen> {
  final _lessonTextController = TextEditingController();
  final _authEmailController = TextEditingController();
  final _authPasswordController = TextEditingController();

  late final ApiService _apiService;
  late final EnglishTtsService _ttsService;

  int? _selectedCategoryId;
  Uint8List? _selectedFileBytes;
  String? _selectedFileName;
  bool _isGenerating = false;
  bool _isSavingCards = false;
  bool _isAuthRegisterMode = false;
  String? _errorMessage;
  AiStudyKitResult? _studyKit;

  @override
  void initState() {
    super.initState();
    _apiService = widget.apiService ?? ApiService.instance;
    _ttsService = widget.ttsService ?? FlutterEnglishTtsService();
    _selectedCategoryId = widget.initialCategory?.id ??
        (widget.categories.isNotEmpty ? widget.categories.first.id : null);
  }

  @override
  void dispose() {
    _lessonTextController.dispose();
    _authEmailController.dispose();
    _authPasswordController.dispose();
    _ttsService.stop();
    super.dispose();
  }

  Future<void> _pickDocument() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['txt', 'md', 'pdf', 'docx'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        setState(() {
          _errorMessage = 'Không thể đọc dữ liệu từ tệp ${file.name}.';
        });
        return;
      }
      setState(() {
        _selectedFileBytes = bytes;
        _selectedFileName = file.name;
        _errorMessage = null;
      });
    } catch (error) {
      setState(() {
        _errorMessage = 'Không thể chọn tệp tài liệu: $error';
      });
    }
  }

  Future<void> _submitBackendAuth() async {
    final email = _authEmailController.text.trim();
    final password = _authPasswordController.text;
    if (email.isEmpty || password.length < 6) {
      setState(() {
        _errorMessage = 'Nhập email hợp lệ và mật khẩu tối thiểu 6 ký tự.';
      });
      return;
    }

    setState(() => _errorMessage = null);
    try {
      final authProvider = context.read<AuthProvider>();
      final ok = await authProvider.authenticateBackend(
        email: email,
        password: password,
        createAccount: _isAuthRegisterMode,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _errorMessage = authProvider.errorMessage ?? 'Không thể xác thực.';
        });
      } else {
        setState(() {});
      }
    } catch (_) {
      // Fallback nếu màn hình được mở độc lập ngoài MultiProvider (ví dụ trong widget test)
      try {
        if (_isAuthRegisterMode) {
          await _apiService.register(
            fullName: email.split('@').first,
            email: email,
            password: password,
          );
        } else {
          await _apiService.login(email: email, password: password);
        }
        if (mounted) setState(() {});
      } on ApiException catch (error) {
        if (mounted) {
          setState(() => _errorMessage = error.message);
        }
      }
    }
  }

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();
    final text = _lessonTextController.text.trim();
    if (text.length < 20 && _selectedFileBytes == null) {
      setState(() {
        _errorMessage =
            'Vui lòng nhập ít nhất 20 ký tự nội dung bài học hoặc chọn một tệp tài liệu.';
      });
      return;
    }

    setState(() {
      _isGenerating = true;
      _errorMessage = null;
    });

    try {
      final result = await _apiService.generateFlashcards(
        text: text.isEmpty ? null : text,
        fileBytes: _selectedFileBytes,
        fileName: _selectedFileName,
      );
      if (_selectedFileBytes != null && _selectedFileName != null) {
        await SupabaseSyncService.instance.backupDocumentIfReady(
          bytes: _selectedFileBytes!,
          fileName: _selectedFileName!,
        );
      }
      if (mounted) {
        setState(() {
          _studyKit = result;
          _isGenerating = false;
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = error.message;
          _isGenerating = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể tạo bộ thẻ AI: $error';
          _isGenerating = false;
        });
      }
    }
  }

  Future<void> _saveCardsToSubject() async {
    final kit = _studyKit;
    if (kit == null || kit.flashcards.isEmpty || _isSavingCards) return;

    setState(() => _isSavingCards = true);
    try {
      var targetSubjectId = _selectedCategoryId;
      targetSubjectId ??= await widget.repository.createCategory(
        'Bài học AI ${DateTime.now().day}/${DateTime.now().month}',
      );

      for (final card in kit.flashcards) {
        await widget.repository.createCard(
          subjectId: targetSubjectId,
          front: card.front,
          back: card.back,
          ipa: card.ipa,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã lưu ${kit.flashcards.length} flashcard vào bộ thẻ!',
          ),
        ),
      );
      setState(() {
        _selectedCategoryId = targetSubjectId;
        _isSavingCards = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể lưu thẻ vào SQLite: $error';
          _isSavingCards = false;
        });
      }
    }
  }

  Future<void> _showServerConfigDialog() async {
    final controller = TextEditingController(text: _apiService.baseUrl);
    final updated = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Địa chỉ máy chủ Backend'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Base URL',
            hintText: 'http://10.0.2.2:8000',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated != null && updated.isNotEmpty) {
      await _apiService.persistBaseUrl(updated);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'AI Tạo Flashcard & Quiz',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Cấu hình máy chủ Backend',
            onPressed: _showServerConfigDialog,
            icon: const Icon(Icons.dns_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            if (!_apiService.hasToken) ...[
              _buildJwtLoginCard(theme),
              const SizedBox(height: 14),
            ],
            _buildInputCard(theme),
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.wifi_off_rounded, color: theme.colorScheme.error),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_studyKit != null) ...[
              const SizedBox(height: 16),
              _buildResultSection(theme, _studyKit!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildJwtLoginCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kết nối JWT Backend (${_apiService.baseUrl})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'API /api/ai/generate-flashcards yêu cầu JWT Token. Đăng nhập hoặc tạo nhanh tài khoản Backend:',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _authEmailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _authPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Mật khẩu (>= 6 ký tự)',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                TextButton(
                  onPressed: () => setState(
                    () => _isAuthRegisterMode = !_isAuthRegisterMode,
                  ),
                  child: Text(
                    _isAuthRegisterMode
                        ? 'Đã có tài khoản? Đăng nhập'
                        : 'Chưa có tài khoản? Đăng ký',
                  ),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _submitBackendAuth,
                  child: Text(_isAuthRegisterMode ? 'Đăng ký' : 'Đăng nhập'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Nội dung bài học hoặc tài liệu',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _lessonTextController,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText: 'Dán văn bản bài giảng, ghi chú hoặc từ vựng tiếng Anh...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: _isGenerating ? null : _pickDocument,
                  icon: const Icon(Icons.attach_file_rounded, size: 18),
                  label: const Text('Chọn file (.txt/.pdf/.docx)'),
                ),
                if (_selectedFileName != null)
                  Chip(
                    label: Text(
                      _selectedFileName!,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onDeleted: () => setState(() {
                      _selectedFileBytes = null;
                      _selectedFileName = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _isGenerating ? null : _generate,
              icon: _isGenerating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_rounded),
              label: Text(
                _isGenerating
                    ? 'AI đang tóm tắt & tạo câu hỏi...'
                    : 'Tạo tóm tắt, Flashcards & Quiz',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultSection(ThemeData theme, AiStudyKitResult kit) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tóm tắt bài học',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(kit.summary),
                if (kit.keyPoints.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final point in kit.keyPoints)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $point'),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (kit.flashcards.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  'Flashcards (${kit.flashcards.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (widget.categories.isNotEmpty)
                DropdownButton<int>(
                  value: _selectedCategoryId,
                  items: [
                    for (final cat in widget.categories)
                      DropdownMenuItem(value: cat.id, child: Text(cat.name)),
                  ],
                  onChanged: (val) => setState(() => _selectedCategoryId = val),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final card in kit.flashcards)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  card.front,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  card.ipa != null && card.ipa!.isNotEmpty
                      ? '${card.ipa}\n${card.back}'
                      : card.back,
                ),
                trailing: IconButton(
                  tooltip: 'Phát âm',
                  onPressed: () => _ttsService.speak(card.front),
                  icon: const Icon(Icons.volume_up_rounded),
                ),
              ),
            ),
          FilledButton.tonalIcon(
            onPressed: _isSavingCards ? null : _saveCardsToSubject,
            icon: const Icon(Icons.save_alt_rounded),
            label: Text(
              _isSavingCards
                  ? 'Đang lưu...'
                  : 'Lưu tất cả thẻ vào SQLite',
            ),
          ),
        ],
        if (kit.quiz.isNotEmpty) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _AiQuizPlayerScreen(questions: kit.quiz),
              ),
            ),
            icon: const Icon(Icons.quiz_rounded),
            label: Text('Làm Quiz AI (${kit.quiz.length} câu)'),
          ),
        ],
      ],
    );
  }
}

class _AiQuizPlayerScreen extends StatefulWidget {
  const _AiQuizPlayerScreen({required this.questions});

  final List<AiGeneratedQuizQuestion> questions;

  @override
  State<_AiQuizPlayerScreen> createState() => _AiQuizPlayerScreenState();
}

class _AiQuizPlayerScreenState extends State<_AiQuizPlayerScreen> {
  int _index = 0;
  int _score = 0;
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_index >= widget.questions.length) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kết quả Quiz AI')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$_score / ${widget.questions.length} câu đúng',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Hoàn tất'),
              ),
            ],
          ),
        ),
      );
    }

    final q = widget.questions[_index];
    return Scaffold(
      appBar: AppBar(
        title: Text('Quiz AI (${_index + 1}/${widget.questions.length})'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              q.question,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < q.options.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.all(14),
                    backgroundColor: _selected == null
                        ? null
                        : i == q.correctIndex
                            ? Colors.green.withValues(alpha: 0.14)
                            : (i == _selected
                                ? Colors.red.withValues(alpha: 0.14)
                                : null),
                  ),
                  onPressed: _selected != null
                      ? null
                      : () => setState(() {
                            _selected = i;
                            if (i == q.correctIndex) _score++;
                          }),
                  child: Text(q.options[i]),
                ),
              ),
            if (_selected != null) ...[
              const SizedBox(height: 8),
              Text(
                q.explanation,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const Spacer(),
            FilledButton(
              onPressed: _selected == null
                  ? null
                  : () => setState(() {
                        _index++;
                        _selected = null;
                      }),
              child: Text(
                _index + 1 < widget.questions.length
                    ? 'Câu tiếp theo'
                    : 'Xem kết quả',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
