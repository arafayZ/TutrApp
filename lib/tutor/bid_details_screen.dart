import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/custom_tab_header.dart';
import 'course_detail_screen.dart';
import 'student_profile_screen.dart';
import '../services/connection_service.dart';
import '../config/api_config.dart';
import '../utils/status_bar_config.dart';

// --- COURSE COLORS (Same as dashboard) ---
class CourseColors {
  static const List<Color> colors = [
    Color(0xFF1A1A2E),
    Color(0xFF16213E),
    Color(0xFF0F3460),
    Color(0xFF8B1E3F),
    Color(0xFF2C3E50),
    Color(0xFF1B4F72),
    Color(0xFF145A32),
    Color(0xFF7B2C3E),
    Color(0xFF4A235A),
    Color(0xFF1C2833),
    Color(0xFF6E2C00),
    Color(0xFF0B5345),
    Color(0xFF424949),
    Color(0xFF5D4037),
    Color(0xFF283747),
    Color(0xFF7E5109),
    Color(0xFF4A4A4A),
    Color(0xFF3E2723),
    Color(0xFF1A237E),
  ];

  static Color getCourseColor(int courseId) {
    return colors[courseId % colors.length];
  }
}

class BidDetailsScreen extends StatefulWidget {
  final int courseId;
  final String studentName;
  final int studentId;
  final bool isRequest;
  final VoidCallback? onRefresh;

  const BidDetailsScreen({
    super.key,
    required this.courseId,
    required this.studentName,
    required this.studentId,
    required this.isRequest,
    this.onRefresh,
  });

  @override
  State<BidDetailsScreen> createState() => _BidDetailsScreenState();
}

class _BidDetailsScreenState extends State<BidDetailsScreen> {
  String _selectedStatus = "";
  bool _isLoading = false;
  bool _isFetching = true;
  bool _isRefreshing = false;

  // Bid Data from API
  Map<String, dynamic>? _bidData;

  // Student Data
  String? _studentImage;
  String? _studentName;
  int? _studentId;

  // Course Data
  int? _courseId;
  String? _courseName;
  int? _originalPrice;
  int? _studentOffer;
  int? _tutorOffer;
  int? _connectionId;
  String? _status;

  // Course Details from API
  String _courseCategory = '';
  double _courseRating = 0.0;
  String _courseTeachingMode = '';

  // Tutor Info
  int _tutorId = 0;


  DateTime? _expiresAt;
  DateTime? _studentRespondedAt;
  DateTime? _tutorRespondedAt;
  Timer? _countdownTimer;
  Duration _remainingTime = Duration.zero;

  @override
  void initState() {
    super.initState();
    StatusBarConfig.setLightStatusBar();
    _loadTutorIdAndFetchData();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadTutorIdAndFetchData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    _tutorId = prefs.getInt('profileId') ?? 0;
    await _fetchBidData();
  }

  Future<void> _fetchBidData() async {
    if (_isRefreshing) return;

    setState(() => _isFetching = true);

    try {
      final response = await ConnectionService.getTutorBidForCourseAndStudent(
          _tutorId, widget.courseId, widget.studentId);

      if (response.isNotEmpty) {
        setState(() {
          _bidData = response;
          _studentId = widget.studentId;
          _studentName = widget.studentName;
          _studentImage = response['studentImage']?.toString() ?? '';
          _connectionId = _convertToInt(response['connectionId']);
          _courseId = response['courseId'] ?? widget.courseId;
          _courseName = response['subject']?.toString() ?? 'Course';
          _originalPrice = _convertToInt(response['originalPrice']);
          _studentOffer = _convertToInt(
              response['studentBidPrice'] ??
                  response['studentCounterOffer'] ??
                  0
          );
          _tutorOffer = _convertToInt(
              response['tutorOffer'] ??
                  response['tutorCounterOffer'] ??
                  0
          );
          _status = response['status']?.toString() ?? 'NEGOTIATING';
          _courseCategory = response['category']?.toString() ?? 'General';
          _courseRating = response['averageRating']?.toDouble() ?? 0.0;
          _courseTeachingMode = response['teachingMode']?.toString() ?? 'ONLINE';
          _isFetching = false;
          _isRefreshing = false;


          _expiresAt = _parseDateTime(response['expiresAt']);
          _studentRespondedAt = _parseDateTime(response['studentRespondedAt']);
          _tutorRespondedAt = _parseDateTime(response['tutorRespondedAt']);
        });
        _startCountdown();
      } else {
        setState(() {
          _isFetching = false;
          _isRefreshing = false;
        });
        _showErrorDialog('No bid found for this student');
      }
    } catch (e) {
      setState(() {
        _isFetching = false;
        _isRefreshing = false;
      });
      _showErrorDialog(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _refreshData() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    await _fetchBidData();
    widget.onRefresh?.call();
  }

  DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  void _startCountdown() {
    _countdownTimer?.cancel();

    if (_expiresAt == null) {
      setState(() => _remainingTime = Duration.zero);
      return;
    }

    void tick() {
      if (!mounted) return;
      final remaining = _expiresAt!.difference(DateTime.now());
      setState(() {
        _remainingTime = remaining.isNegative ? Duration.zero : remaining;
      });
    }

    tick();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  // ✅ NEW — decide label based on status + who responded last
  String _getCountdownLabel() {
    if (_expiresAt == null) return '';
    if (_remainingTime == Duration.zero) return 'This bid has expired';

    final h = _remainingTime.inHours;
    final m = _remainingTime.inMinutes % 60;
    final s = _remainingTime.inSeconds % 60;
    final timeStr = '${h}h ${m}m ${s}s';

    final status = _status?.toUpperCase() ?? '';

    if (status == 'PENDING') {
      return 'Expires in $timeStr — tutor must respond';
    }
    if (status == 'NEGOTIATING') {
      final studentLast = _studentRespondedAt != null &&
          (_tutorRespondedAt == null ||
              _studentRespondedAt!.isAfter(_tutorRespondedAt!));
      return 'Expires in $timeStr — ${studentLast ? "tutor" : "student"} must respond';
    }
    return '';
  }

  bool _shouldShowCountdown() {
    if (_expiresAt == null) return false;
    final status = _status?.toUpperCase() ?? '';
    return status == 'PENDING' || status == 'NEGOTIATING';
  }

  int _convertToInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    return 0;
  }

  String _getCategoryDisplayName(String category) {
    switch (category.toUpperCase()) {
      case 'MATRIC':
        return 'Matric';
      case 'INTERMEDIATE':
        return 'Intermediate';
      case 'O_LEVEL':
        return 'O Level';
      case 'A_LEVEL':
        return 'A Level';
      case 'ENTRY_TEST':
        return 'Entrance Test';
      default:
        return category;
    }
  }

  String _formatTeachingMode(String mode) {
    switch (mode.toUpperCase()) {
      case 'ONLINE':
        return 'Online';
      case 'STUDENT_HOME':
        return "Student's Home";
      case 'TUTOR_HOME':
        return "Tutor's Home";
      default:
        return mode;
    }
  }

  Future<void> _acceptBid() async {
    setState(() => _isLoading = true);

    try {
      await ConnectionService.tutorRespond(
        _connectionId!,
        accept: true,
      );

      if (mounted) {
        setState(() => _isLoading = false);
        _showSuccessPopup();
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showErrorDialog("Failed to accept: ${e.toString().replaceFirst('Exception: ', '')}");
    }
  }

  Future<void> _rejectBid() async {
    setState(() => _isLoading = true);

    try {
      await ConnectionService.tutorRespond(
        _connectionId!,
        accept: false,
      );

      if (mounted) {
        setState(() {
          _isLoading = false;
          _selectedStatus = "Rejected";
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Offer rejected successfully"),
            backgroundColor: Colors.orange,
            duration: Duration(milliseconds: 1500),
          ),
        );

        Future.delayed(const Duration(milliseconds: 1500), () {
          if (mounted) {
            Navigator.pop(context, true);
          }
        });
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showErrorDialog("Failed to reject: ${e.toString().replaceFirst('Exception: ', '')}");
    }
  }

  Future<void> _sendCounterOffer(int amount) async {
    setState(() => _isLoading = true);

    try {
      await ConnectionService.tutorRespond(
        _connectionId!,
        accept: false,
        counterOffer: amount,
      );

      if (mounted) {
        setState(() => _isLoading = false);
        _showCounterSuccessPopup();
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showErrorDialog("Failed to send counter offer: ${e.toString().replaceFirst('Exception: ', '')}");
    }
  }

  void _showSuccessPopup() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 80,
                width: 80,
                decoration: const BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, color: Colors.white, size: 50),
              ),
              const SizedBox(height: 20),
              const Text("Congratulations!",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
              const SizedBox(height: 10),
              Text(
                "You're now connected with $_studentName.",
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onRefresh?.call();
                  Navigator.pop(context, true);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text("OK", style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCounterSuccessPopup() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 80,
                width: 80,
                decoration: const BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, color: Colors.white, size: 50),
              ),
              const SizedBox(height: 20),
              const Text("Offer Sent!",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
              const SizedBox(height: 10),
              const Text(
                "Your counter offer has been sent to the student.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onRefresh?.call();
                  Navigator.pop(context, true);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text("OK", style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Error", style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text(message),
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK", style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  void _showAcceptConfirmationDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            "Accept Offer",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
          ),
          content: const Text(
            "Are you sure you want to accept this offer?",
            style: TextStyle(fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("No", style: TextStyle(color: Colors.grey, fontSize: 16)),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _acceptBid();
              },
              child: const Text("Yes, Accept", style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          ],
        );
      },
    );
  }

  void _showRejectConfirmationDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            "Reject Offer",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
          ),
          content: const Text(
            "Are you sure you want to reject this offer?",
            style: TextStyle(fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("No", style: TextStyle(color: Colors.grey, fontSize: 16)),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _rejectBid();
              },
              child: const Text("Yes, Reject", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          ],
        );
      },
    );
  }

  void _showCounterOfferPopup() {
    final TextEditingController _amountController = TextEditingController();
    String? _errorMessage;

    final int minOffer = (_studentOffer ?? 0) + 1;
    final int maxOffer = (_tutorOffer != null && _tutorOffer! > 0)
        ? _tutorOffer! - 1
        : (_originalPrice ?? 0) - 1;

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        child: StatefulBuilder(
          builder: (context, setDialogState) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Original Price: ",
                          style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.w500),
                        ),
                        Text(
                          "${_originalPrice ?? 0} PKR",
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.blue),
                          overflow: TextOverflow.ellipsis,
                          softWrap: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: Colors.amber.shade100,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Center(child: Text("💰", style: TextStyle(fontSize: 16))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text("Offer Range",
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey)),
                              const SizedBox(height: 2),
                              Text(
                                "Min: $minOffer PKR | Max: $maxOffer PKR",
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.black87),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("Enter Your Offer",
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87)),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: _errorMessage != null ? Colors.red : Colors.grey.shade300,
                            width: _errorMessage != null ? 1.5 : 1,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: const BorderRadius.only(
                                  topLeft: Radius.circular(12),
                                  bottomLeft: Radius.circular(12),
                                ),
                              ),
                              child: const Text("PKR",
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black87)),
                            ),
                            Expanded(
                              child: TextField(
                                controller: _amountController,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                                onChanged: (value) {
                                  if (_errorMessage != null) {
                                    setDialogState(() => _errorMessage = null);
                                  }
                                },
                                decoration: const InputDecoration(
                                  hintText: "Enter amount",
                                  hintStyle: TextStyle(color: Colors.grey, fontSize: 14),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8, left: 4),
                          child: Row(
                            children: [
                              Icon(Icons.error_outline, size: 12, color: Colors.red.shade600),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(_errorMessage!,
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Colors.red.shade600)),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.grey.shade700,
                            side: BorderSide(color: Colors.grey.shade300),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text("Cancel", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            final String input = _amountController.text.trim();
                            final int? amount = int.tryParse(input);

                            if (input.isEmpty) {
                              setDialogState(() => _errorMessage = "Please enter an amount");
                            } else if (amount == null) {
                              setDialogState(() => _errorMessage = "Please enter a valid number");
                            } else if (amount < minOffer) {
                              setDialogState(() => _errorMessage = "Minimum offer is $minOffer PKR");
                            } else if (amount > maxOffer) {
                              setDialogState(() => _errorMessage = "Offer must be less than $maxOffer PKR");
                            } else {
                              Navigator.pop(context);
                              _sendCounterOffer(amount);
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text("Send Offer",
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final yourOfferPrice = _tutorOffer ?? 0;
    final categoryDisplay = _getCategoryDisplayName(_courseCategory);
    final teachingModeDisplay = _formatTeachingMode(_courseTeachingMode);
    final courseColor = CourseColors.getCourseColor(_courseId ?? widget.courseId);

    if (_isFetching) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FB),
        body: const Center(child: CircularProgressIndicator(color: Colors.black)),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FB),
      body: RefreshIndicator(
        onRefresh: _refreshData,
        color: Colors.black,
        backgroundColor: Colors.white,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(30),
                        bottomRight: Radius.circular(30),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black12,
                          blurRadius: 15,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: GestureDetector(
                                onTap: () => Navigator.pop(context),
                                child: Container(
                                  width: 45,
                                  height: 45,
                                  decoration: const BoxDecoration(
                                    color: Colors.black,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.arrow_back,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                            const Text(
                              "Bid Details",
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          onTap: () async {
                            final result = await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => CourseDetailScreen(
                                  courseId: _courseId ?? widget.courseId,
                                  onCourseUpdated: () {},
                                ),
                              ),
                            );
                            if (result == true) {
                              _refreshData();
                            }
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(15),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 85,
                                  height: 85,
                                  decoration: BoxDecoration(
                                    color: courseColor,
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                  child: Center(
                                    child: Image.asset(
                                      'assets/icon/app_icon.png',
                                      width: 40,
                                      height: 40,
                                      color: Colors.white,
                                      errorBuilder: (context, error, stackTrace) {
                                        return Text(
                                          _courseName?[0].toUpperCase() ?? 'C',
                                          style: const TextStyle(
                                            fontSize: 30,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 15),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text("Tutor", style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 12)),
                                      const SizedBox(height: 4),
                                      Text(_courseName ?? 'Course', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Text("${_originalPrice ?? 0} PKR", style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 14)),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.grey.shade100,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(categoryDisplay, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          const Icon(Icons.star, color: Colors.amber, size: 14),
                                          const SizedBox(width: 4),
                                          Text(_courseRating.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                          const SizedBox(width: 12),
                                          Icon(
                                            teachingModeDisplay == 'Online' ? Icons.wifi :
                                            teachingModeDisplay == "Student's Home" ? Icons.home : Icons.location_city,
                                            size: 12,
                                            color: Colors.grey,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(teachingModeDisplay, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
                                        ],
                                      ),
                                    ],
                                  ),
                                )
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 25),
                        const Text("Student",
                            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black, fontSize: 16)),
                        const SizedBox(height: 12),
                        InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => StudentProfileScreen(
                                  student: StudentDetails(
                                    id: _studentId?.toString() ?? "0",
                                    connectionId: _connectionId?.toString() ?? "0",
                                    name: _studentName ?? widget.studentName,
                                    profilePic: _studentImage ?? '',
                                    location: _bidData?['location'] ?? "Not specified",
                                    dob: "Not specified",
                                    gender: _bidData?['gender'] ?? "Not specified",
                                    college: "Not specified",
                                    school: "Not specified",
                                    phone: _bidData?['phoneNumber'] ?? "Not available",
                                    email: _bidData?['email'] ?? "Not available",
                                  ),
                                  onDisconnect: (String id) => debugPrint("Disconnected: $id"),
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(15),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15),
                              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 5)],
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 25,
                                  backgroundColor: Colors.grey.shade300,
                                  backgroundImage: _studentImage != null && _studentImage!.isNotEmpty
                                      ? NetworkImage('${ApiConfig.baseUrl}$_studentImage')
                                      : null,
                                  child: _studentImage == null || _studentImage!.isEmpty
                                      ? const Icon(Icons.person, color: Colors.grey, size: 25)
                                      : null,
                                ),
                                const SizedBox(width: 15),
                                Text(_studentName ?? widget.studentName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 30),

                        // ✅ NEW — countdown banner
                        if (_shouldShowCountdown()) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: _remainingTime.inHours < 6
                                  ? Colors.red.shade50
                                  : Colors.amber.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _remainingTime.inHours < 6
                                    ? Colors.red.shade300
                                    : Colors.amber.shade300,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.timer_outlined,
                                  size: 22,
                                  color: _remainingTime.inHours < 6
                                      ? Colors.red.shade700
                                      : Colors.amber.shade800,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _getCountdownLabel(),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: _remainingTime.inHours < 6
                                          ? Colors.red.shade700
                                          : Colors.amber.shade800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],

                        if (!widget.isRequest) ...[
                          _PriceRow(
                            label: "Your Offer:",
                            price: "$yourOfferPrice PKR",
                            color: Colors.red,
                          ),
                          const SizedBox(height: 15),
                          _PriceRow(
                            label: "Student Offer:",
                            price: "${_studentOffer ?? 0} PKR",
                            color: Colors.red,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_selectedStatus != "Rejected") ...[
                _ActionButton(
                  label: widget.isRequest ? "Accept Request" : "Accept Offer",
                  color: Colors.black,
                  onTap: _showAcceptConfirmationDialog,
                  isLoading: _isLoading,
                ),
                if (!widget.isRequest)
                  _ActionButton(
                    label: "Counter Offer",
                    color: const Color(0xFFE0E0E0),
                    textColor: Colors.black,
                    onTap: _showCounterOfferPopup,
                    isLoading: _isLoading,
                  ),
                _ActionButton(
                  label: widget.isRequest ? "Reject Request" : "Reject Offer",
                  color: const Color(0xFFE0E0E0),
                  textColor: Colors.black,
                  onTap: _showRejectConfirmationDialog,
                  isLoading: _isLoading,
                ),
              ] else ...[
                const _RejectedStatusBox(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// --- PRICE ROW ---
class _PriceRow extends StatelessWidget {
  final String label;
  final String price;
  final Color color;

  const _PriceRow({required this.label, required this.price, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
        Text(price, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }
}

// --- ACTION BUTTON ---
class _ActionButton extends StatelessWidget {
  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback onTap;
  final bool isLoading;

  const _ActionButton({
    required this.label,
    required this.color,
    this.textColor = Colors.white,
    required this.onTap,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: double.infinity,
        height: 60,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          ),
          onPressed: isLoading ? null : onTap,
          child: isLoading
              ? const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          )
              : Text(label, style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 16)),
        ),
      ),
    );
  }
}

// --- REJECTED STATUS BOX ---
class _RejectedStatusBox extends StatelessWidget {
  const _RejectedStatusBox();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.cancel_outlined, color: Colors.red),
          SizedBox(width: 10),
          Text("Offer Rejected", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}