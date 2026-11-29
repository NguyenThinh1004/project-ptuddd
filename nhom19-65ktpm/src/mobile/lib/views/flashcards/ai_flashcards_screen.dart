import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/audio_services.dart';
import '../../services/flashcard_repository.dart';
import '../../services/supabase_sync_service.dart';

class PickedDocumentData {
  const PickedDocumentData({
    required this.fileName,
    required this.bytes,
  });

  final String fileName;
  final Uint8List bytes;
}

class AiFlashcardsScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final service = apiService ?? ApiService.instance;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'AI Tạo Flashcard & Quiz',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Cấu hình máy chủ Backend',
            onPressed: () => showBackendServerConfigDialog(context, service),
            icon: const Icon(Icons.dns_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: SubjectDocumentsAiView(
          categories: categories,
          repository: repository,
          initialCategory: initialCategory,
          apiService: service,
          ttsService: ttsService,
        ),
      ),
    );
  }
}

Future<bool> showBackendServerConfigDialog(
  BuildContext context,
  ApiService apiService,
) async {
  final controller = TextEditingController(text: apiService.baseUrl);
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
    await apiService.persistBaseUrl(updated);
    return true;
  }
  return false;
}

class SubjectDocumentsAiView extends StatefulWidget {
  const SubjectDocumentsAiView({
    super.key,
    required this.categories,
    required this.repository,
    this.fixedSubject,
    this.initialCategory,
    this.apiService,
    this.ttsService,
    this.onCardsSaved,
    this.onDocumentsChanged,
    this.onQuizGenerated,
    this.documentPicker,
  });

  final List<FlashcardCategory> categories;
  final FlashcardRepository repository;
  final FlashcardCategory? fixedSubject;
  final FlashcardCategory? initialCategory;
  final ApiService? apiService;
  final EnglishTtsService? ttsService;
  final VoidCallback? onCardsSaved;
  final VoidCallback? onDocumentsChanged;
  final ValueChanged<List<AiGeneratedQuizQuestion>>? onQuizGenerated;
  final Future<PickedDocumentData?> Function()? documentPicker;

  @override
  State<SubjectDocumentsAiView> createState() => _SubjectDocumentsAiViewState();
}

class _SubjectDocumentsAiViewState extends State<SubjectDocumentsAiView> {
  final _lessonTextController = TextEditingController();
  final _authEmailController = TextEditingController();
  final _authPasswordController = TextEditingController();

  late final ApiService _apiService;
  late final EnglishTtsService _ttsService;

  int? _selectedCategoryId;
  int? _activeDocumentId;
  Uint8List? _selectedFileBytes;
  String? _selectedFileName;
  bool _isLoadingDocuments = false;
  bool _isSavingDocument = false;
  bool _isGenerating = false;
  bool _isSavingCards = false;
  bool _isAuthRegisterMode = false;
  String? _errorMessage;
  bool _lastErrorIsNetwork = false;
  AiStudyKitResult? _studyKit;
  List<SubjectDocument> _documents = const [];

  @override
  void initState() {
    super.initState();
    _apiService = widget.apiService ?? ApiService.instance;
    _ttsService = widget.ttsService ?? FlutterEnglishTtsService();
    _selectedCategoryId = widget.fixedSubject?.id ??
        widget.initialCategory?.id ??
        (widget.categories.isNotEmpty ? widget.categories.first.id : null);
    if (widget.fixedSubject != null) {
      _loadDocuments();
    }
  }

  @override
  void dispose() {
    _lessonTextController.dispose();
    _authEmailController.dispose();
    _authPasswordController.dispose();
    _ttsService.stop();
    super.dispose();
  }

  Future<void> _loadDocuments() async {
    final subject = widget.fixedSubject;
    if (subject == null) return;
    setState(() => _isLoadingDocuments = true);
    try {
      final docs = await widget.repository.getDocuments(subject.id);
      if (mounted) {
        setState(() {
          _documents = docs;
          _isLoadingDocuments = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể tải tài liệu môn học: $error';
          _isLoadingDocuments = false;
        });
      }
    }
  }

  Future<PickedDocumentData?> _pickFromDevice() async {
    if (widget.documentPicker != null) {
      return widget.documentPicker!.call();
    }
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['txt', 'md', 'pdf', 'docx'],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return PickedDocumentData(fileName: file.name, bytes: bytes);
  }

  static String _extensionOf(String fileName) {
    final idx = fileName.lastIndexOf('.');
    if (idx < 0 || idx == fileName.length - 1) return '';
    return fileName.substring(idx + 1).toLowerCase();
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<int?> _persistSubjectDocument({
    required String fileName,
    required Uint8List bytes,
    String notesText = '',
  }) async {
    final subject = widget.fixedSubject;
    if (subject == null) return null;

    final remotePath = await SupabaseSyncService.instance.backupDocumentIfReady(
      bytes: bytes,
      fileName: fileName,
    );
    final docId = await widget.repository.saveDocument(
      subjectId: subject.id,
      fileName: fileName,
      fileExt: _extensionOf(fileName),
      fileSize: bytes.length,
      contentBytes: bytes,
      notesText: notesText,
      remotePath: remotePath,
    );
    await _loadDocuments();
    widget.onDocumentsChanged?.call();
    return docId;
  }

  Future<void> _saveNewDocumentToLibrary() async {
    if (widget.fixedSubject == null || _isSavingDocument) return;
    setState(() {
      _isSavingDocument = true;
      _errorMessage = null;
    });
    try {
      final picked = await _pickFromDevice();
      if (picked == null) {
        if (mounted) setState(() => _isSavingDocument = false);
        return;
      }
      if (picked.bytes.isEmpty) {
        if (mounted) {
          setState(() {
            _errorMessage = 'Không thể đọc dữ liệu từ tệp ${picked.fileName}.';
            _isSavingDocument = false;
          });
        }
        return;
      }

      final docId = await _persistSubjectDocument(
        fileName: picked.fileName,
        bytes: picked.bytes,
      );
      if (!mounted) return;
      setState(() {
        _selectedFileBytes = picked.bytes;
        _selectedFileName = picked.fileName;
        _activeDocumentId = docId;
        _isSavingDocument = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã lưu tài liệu “${picked.fileName}” vào môn học.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể lưu tài liệu: $error';
          _isSavingDocument = false;
        });
      }
    }
  }

  Future<void> _saveNoteDocument() async {
    final subject = widget.fixedSubject;
    if (subject == null) return;
    final text = _lessonTextController.text.trim();
    if (text.length < 10) {
      setState(() {
        _errorMessage = 'Nhập ít nhất 10 ký tự ghi chú để lưu thành tài liệu.';
      });
      return;
    }

    final nameController = TextEditingController(
      text: 'Ghi chú ${DateTime.now().day}-${DateTime.now().month}.txt',
    );
    final chosenName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Lưu ghi chú thành tài liệu'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: 'Tên tài liệu',
            hintText: 'bai_giang_chuong_1.txt',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, nameController.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (chosenName == null || chosenName.isEmpty) return;

    final fileName =
        chosenName.contains('.') ? chosenName : '$chosenName.txt';
    final bytes = Uint8List.fromList(utf8.encode(text));
    final docId = await _persistSubjectDocument(
      fileName: fileName,
      bytes: bytes,
      notesText: text,
    );
    if (!mounted) return;
    setState(() {
      _selectedFileBytes = bytes;
      _selectedFileName = fileName;
      _activeDocumentId = docId;
      _errorMessage = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã lưu ghi chú “$fileName” vào kho tài liệu.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _pickDocumentForAi() async {
    try {
      final picked = await _pickFromDevice();
      if (picked == null) return;
      if (picked.bytes.isEmpty) {
        setState(() {
          _errorMessage = 'Không thể đọc dữ liệu từ tệp ${picked.fileName}.';
        });
        return;
      }
      int? savedDocId;
      if (widget.fixedSubject != null) {
        savedDocId = await _persistSubjectDocument(
          fileName: picked.fileName,
          bytes: picked.bytes,
        );
      }
      if (!mounted) return;
      setState(() {
        _selectedFileBytes = picked.bytes;
        _selectedFileName = picked.fileName;
        _activeDocumentId = savedDocId;
        _errorMessage = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể chọn tệp tài liệu: $error';
        });
      }
    }
  }

  void _loadSavedDocumentIntoAi(SubjectDocument doc) {
    setState(() {
      _activeDocumentId = doc.id;
      _selectedFileBytes = doc.contentBytes;
      _selectedFileName = doc.fileName;
      if (doc.notesText.isNotEmpty && _lessonTextController.text.trim().isEmpty) {
        _lessonTextController.text = doc.notesText;
      }
      _errorMessage = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã nạp “${doc.fileName}” vào trình tạo AI bên dưới.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _previewSavedDocument(SubjectDocument doc) async {
    String bodyText = '';
    if (doc.notesText.isNotEmpty) {
      bodyText = doc.notesText;
    } else if ((doc.fileExt == 'txt' || doc.fileExt == 'md') &&
        doc.contentBytes != null) {
      bodyText = utf8.decode(doc.contentBytes!, allowMalformed: true);
    } else if (doc.summaryText != null && doc.summaryText!.isNotEmpty) {
      bodyText = 'Tóm tắt AI:\n${doc.summaryText}';
    } else {
      bodyText =
          'Tệp ${doc.fileExt.toUpperCase()} (${_formatSize(doc.fileSize)}) đã lưu sẵn sàng để AI trích xuất Flashcards & Quiz.';
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(doc.fileName),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(bodyText),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              _loadSavedDocumentIntoAi(doc);
            },
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: const Text('Dùng cho AI'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteSavedDocument(SubjectDocument doc) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa tài liệu?'),
        content: Text('Bạn có chắc muốn xóa “${doc.fileName}” khỏi môn học?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.repository.deleteDocument(doc.id);
    if (_activeDocumentId == doc.id) {
      _activeDocumentId = null;
      _selectedFileBytes = null;
      _selectedFileName = null;
    }
    await _loadDocuments();
    widget.onDocumentsChanged?.call();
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
            'Vui lòng nhập ít nhất 20 ký tự nội dung bài học hoặc chọn một tệp tài liệu (.txt/.pdf/.docx).';
      });
      return;
    }

    setState(() {
      _isGenerating = true;
      _errorMessage = null;
      _lastErrorIsNetwork = false;
    });

    try {
      final result = await _apiService.generateFlashcards(
        text: text.isEmpty ? null : text,
        fileBytes: _selectedFileBytes,
        fileName: _selectedFileName,
      );
      if (_selectedFileBytes != null && _selectedFileName != null) {
        if (_activeDocumentId == null && widget.fixedSubject != null) {
          _activeDocumentId = await _persistSubjectDocument(
            fileName: _selectedFileName!,
            bytes: _selectedFileBytes!,
            notesText: text,
          );
        } else if (widget.fixedSubject == null) {
          await SupabaseSyncService.instance.backupDocumentIfReady(
            bytes: _selectedFileBytes!,
            fileName: _selectedFileName!,
          );
        }
      }
      if (_activeDocumentId != null && result.summary.isNotEmpty) {
        await widget.repository.updateDocumentSummary(
          documentId: _activeDocumentId!,
          summaryText: result.summary,
        );
        await _loadDocuments();
      }
      if (mounted) {
        widget.onQuizGenerated?.call(result.quiz);
        setState(() {
          _studyKit = result;
          _isGenerating = false;
        });
      }
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await _apiService.clearSession();
      }
      if (mounted) {
        setState(() {
          _errorMessage = error.message;
          _lastErrorIsNetwork = error.isNetworkError;
          _isGenerating = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể tạo bộ thẻ AI: $error';
          _lastErrorIsNetwork = false;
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
      var targetSubjectId = widget.fixedSubject?.id ?? _selectedCategoryId;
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
      widget.onCardsSaved?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.fixedSubject != null
                ? 'Đã lưu ${kit.flashcards.length} flashcard vào môn ${widget.fixedSubject!.name}!'
                : 'Đã lưu ${kit.flashcards.length} flashcard vào bộ thẻ!',
          ),
          behavior: SnackBarBehavior.floating,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (widget.fixedSubject != null) ...[
          _buildDocumentsVaultCard(theme),
          const SizedBox(height: 14),
        ],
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                if (_lastErrorIsNetwork) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () async {
                      if (await showBackendServerConfigDialog(
                            context,
                            _apiService,
                          ) &&
                          mounted) {
                        setState(() {
                          _errorMessage = null;
                          _lastErrorIsNetwork = false;
                        });
                      }
                    },
                    icon: const Icon(Icons.dns_outlined, size: 16),
                    label: Text('Đổi địa chỉ máy chủ (${_apiService.baseUrl})'),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (_studyKit != null) ...[
          const SizedBox(height: 16),
          _buildResultSection(theme, _studyKit!),
        ],
      ],
    );
  }

  Widget _buildDocumentsVaultCard(ThemeData theme) {
    final subject = widget.fixedSubject!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.folder_copy_rounded,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Kho tài liệu ${subject.name} (${_documents.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: _isSavingDocument ? null : _saveNewDocumentToLibrary,
                  icon: _isSavingDocument
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file_rounded, size: 18),
                  label: const Text('Lưu tài liệu'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Lưu tài liệu (.txt, .md, .pdf, .docx) của môn học để xem lại hoặc chuyển đổi thành Flashcards & Quiz bằng AI.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            if (_isLoadingDocuments)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_documents.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Chưa có tài liệu nào được lưu trong môn học này.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
              )
            else
              for (final doc in _documents)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: _activeDocumentId == doc.id
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outlineVariant,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            doc.fileExt == 'pdf'
                                ? Icons.picture_as_pdf_rounded
                                : Icons.description_rounded,
                            color: doc.fileExt == 'pdf'
                                ? const Color(0xFFDC2626)
                                : theme.colorScheme.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  doc.fileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                Text(
                                  '${doc.fileExt.isEmpty ? 'FILE' : doc.fileExt.toUpperCase()} · ${_formatSize(doc.fileSize)}'
                                  '${doc.remotePath != null ? ' · Đã sao lưu Cloud' : ''}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.5,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Xóa tài liệu',
                            onPressed: () => _deleteSavedDocument(doc),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                            ),
                          ),
                        ],
                      ),
                      if (doc.summaryText != null &&
                          doc.summaryText!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          doc.summaryText!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              minimumSize: const Size(0, 34),
                            ),
                            onPressed: () => _previewSavedDocument(doc),
                            icon: const Icon(Icons.visibility_outlined, size: 16),
                            label: const Text('Xem'),
                          ),
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              minimumSize: const Size(0, 34),
                            ),
                            onPressed: () => _loadSavedDocumentIntoAi(doc),
                            icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                            label: const Text('Dùng cho AI'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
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
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Kết nối JWT Backend (${_apiService.baseUrl})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Cấu hình máy chủ Backend',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    if (await showBackendServerConfigDialog(
                          context,
                          _apiService,
                        ) &&
                        mounted) {
                      setState(() {});
                    }
                  },
                  icon: const Icon(Icons.dns_outlined, size: 18),
                ),
              ],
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
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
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
                  FilledButton(
                    onPressed: _submitBackendAuth,
                    child: Text(_isAuthRegisterMode ? 'Đăng ký' : 'Đăng nhập'),
                  ),
                ],
              ),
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
              'AI Chuyển đổi văn bản & tài liệu sang Thẻ + Quiz',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _lessonTextController,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText:
                    'Dán văn bản bài giảng, ghi chú hoặc từ vựng tiếng Anh...',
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
                  onPressed: _isGenerating ? null : _pickDocumentForAi,
                  icon: const Icon(Icons.attach_file_rounded, size: 18),
                  label: const Text('Chọn file (.txt/.pdf/.docx)'),
                ),
                if (widget.fixedSubject != null)
                  TextButton.icon(
                    onPressed: _isGenerating ? null : _saveNoteDocument,
                    icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                    label: const Text('Lưu văn bản vào kho'),
                  ),
                if (_selectedFileName != null)
                  Chip(
                    label: Text(
                      _selectedFileName!,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onDeleted: () => setState(() {
                      _activeDocumentId = null;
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
              if (widget.fixedSubject == null && widget.categories.isNotEmpty)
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
                  : (widget.fixedSubject != null
                      ? 'Lưu tất cả thẻ vào môn ${widget.fixedSubject!.name}'
                      : 'Lưu tất cả thẻ vào SQLite'),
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
