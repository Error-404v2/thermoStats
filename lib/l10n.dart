import 'package:flutter/widgets.dart';

/// App strings in English and Arabic. Arabic is written as a native speaker
/// would say it in an app (Modern Standard, short and clear), not word-for-word.
class S {
  final bool ar;
  const S(this.ar);

  static S of(BuildContext context) =>
      S(Localizations.localeOf(context).languageCode == 'ar');

  String _(String en, String arText) => ar ? arText : en;

  String get appName => _('Thermo Logger', 'مسجّل الحرارة');
  String get minUnit => _('min', 'دقيقة');
  List<String> get monthNames => ar
      ? const ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو',
          'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر']
      : const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep',
          'Oct', 'Nov', 'Dec'];
  /// Index with DateTime.weekday (1 = Monday).
  List<String> get weekdays => ar
      ? const ['', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد']
      : const ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  String readings(int n) => ar ? '$n قراءة' : '$n readings';
  String get avg => _('avg', 'المتوسط');

  // Export page
  String timesPerDayFor(int n) => ar
      ? (n == 1
          ? 'مرة واحدة يوميًا طوال الشهر'
          : n == 2
              ? 'مرتان يوميًا طوال الشهر'
              : '$n مرات يوميًا طوال الشهر')
      : '$n ${n == 1 ? 'time' : 'times'} a day for the month';
  String get timesOfDay => _('Times of day', 'أوقات اليوم');
  String get addTime => _('Add time', 'إضافة وقت');
  String get timesHelp => _(
      'Tap a time to change it. Every day of the month uses these times.',
      'اضغط على أي وقت لتغييره. كل أيام الشهر تستخدم هذه الأوقات.');
  String get genTimes => _('Generate times', 'توليد الأوقات');
  String get typeTimes => _('Type times', 'إدخال يدوي');
  String get startAt => _('Starts at', 'يبدأ من');
  String get every => _('Every', 'كل');
  String get unitMin => _('minutes', 'دقيقة');
  String get unitHour => _('hours', 'ساعة');
  String get unitDay => _('days', 'يوم');
  String get pointCount => _('Number of points', 'عدد النقاط');
  String get preview => _('Preview', 'معاينة');
  String issues(int n, int total) => ar
      ? '$n من أصل $total بلا قراءة مطابقة تمامًا'
      : '$n of $total have no exact reading';
  String get allExact => _('Every time has an exact reading', 'كل الأوقات لها قراءة مطابقة');
  String get points => _('Points', 'النقاط');

  // Navigation
  String get live => _('Live', 'مباشر');
  String get log => _('Log', 'السجل');
  String get charts => _('Charts', 'الرسوم');
  String get settings => _('Settings', 'الإعدادات');

  // Live page
  String get temperature => _('Temperature', 'الحرارة');
  String get humidity => _('Humidity', 'الرطوبة');
  String get pullHintLive => _('Pull down for a fresh reading',
      'اسحب للأسفل للحصول على قراءة جديدة');
  String get pullHintLog => _('Pull down to re-download the full history from the sensor',
      'اسحب للأسفل لإعادة تنزيل السجل الكامل من الحساس');
  String get sensor => _('Sensor', 'الحساس');
  String get notFoundYet => _('Not found yet', 'لم يُعثر عليه بعد');
  String get battery => _('Battery', 'البطارية');
  String get signal => _('Signal', 'قوة الإشارة');
  String get lastAdvert => _('Last update', 'آخر تحديث');
  String secondsAgo(int s) => ar ? 'قبل $s ث' : '${s}s ago';
  String get interval => _('Sensor memory interval', 'فترة ذاكرة الحساس');
  String get updateEvery =>
      _('Update the screen every', 'تحديث الشاشة كل');
  String liveLabel(int sec) => sec < 60
      ? (ar ? '$sec ث' : '${sec}s')
      : (ar ? '${sec ~/ 60} د' : '${sec ~/ 60}m');
  String get filterTimes => _('Daily times', 'أوقات اليوم');
  String get filterOn => _('Only these times', 'هذه الأوقات فقط');
  String get filterHint => _(
      'Overlay the chosen daily times on the chart',
      'إظهار أوقات اليوم المحددة فوق الرسم');
  String get appLogging => _('App logging', 'تسجيل التطبيق');
  String get appLoggingD => _(
      'How often the app saves its own reading while the phone hears the sensor.',
      'كم مرة يحفظ التطبيق قراءته الخاصة أثناء التقاط الهاتف لإشارة الحساس.');
  String get everyReading => _('Every reading', 'كل قراءة');
  String everyMin(int m) => m >= 60
      ? (ar ? 'كل ${m ~/ 60} ساعة' : 'Every ${m ~/ 60} h')
      : (ar ? 'كل $m دقيقة' : 'Every $m min');
  String get saveAs => _('Save each period as', 'حفظ كل فترة على شكل');
  String get saveAvg => _('Average of the period', 'متوسط الفترة');
  String get saveSnap => _('Reading at that moment', 'القراءة في تلك اللحظة');
  String get sensorMemNote => _(
      'Separate from this, the sensor keeps its own memory every 10 minutes (set in its firmware, it can’t be changed). That memory fills any gaps when the phone was away.',
      'بشكل منفصل، يحتفظ الحساس بذاكرته الخاصة كل 10 دقائق (مضبوطة في برنامجه ولا يمكن تغييرها)، وتُستخدم لملء أي فجوات حين يكون الهاتف بعيدًا.');
  String get week => _('Week', 'أسبوع');
  String minutes(int m) => ar ? '$m د' : '$m min';
  String get stored => _('Stored readings', 'القراءات المحفوظة');
  String get range => _('Range', 'المدى الزمني');
  String get lastSync => _('Last sync', 'آخر مزامنة');
  String get never => _('Never', 'لم تتم بعد');
  String get syncNow => _('Sync history now', 'مزامنة السجل الآن');
  String get noSensor => _('No sensor yet', 'لا يوجد حساس بعد');
  String get noReadings => _('No readings yet', 'لا توجد قراءات بعد');
  String get comingSoon =>
      _('Charts & export are coming next', 'الرسوم البيانية والتصدير قريبًا');

  // Status
  String get stStarting => _('Starting…', 'جارٍ البدء…');
  String get stPermission =>
      _('Bluetooth permission denied', 'تم رفض إذن البلوتوث');
  String get stSearching => _('Searching for the sensor…', 'جارٍ البحث عن الحساس…');
  String get stListening => _('Listening', 'بانتظار البيانات');
  String get stLive => _('Live', 'متصل');
  String get stWaitAdvert =>
      _('Waiting for a reading before syncing…', 'بانتظار قراءة قبل المزامنة…');
  String get stConnecting => _('Connecting…', 'جارٍ الاتصال…');
  String stDownloading(int n) =>
      ar ? 'جارٍ تنزيل $n قراءة…' : 'Downloading $n records…';
  String stSynced(int added, int got) => ar
      ? 'تمت المزامنة: $added جديدة من أصل $got'
      : 'Synced: $added new of $got';
  String stRefreshed(int n) =>
      ar ? 'تم التحديث: استُبدلت $n قراءة من الحساس' : 'Refreshed: $n records replaced';
  String get stFailed => _('Sync failed', 'فشلت المزامنة');
  String get stStale => _('Not hearing the sensor. Is it nearby?',
      'لا يصل أي بث من الحساس، هل هو قريب؟');
  String get stScanError => _('Bluetooth scan error', 'خطأ في البحث عبر البلوتوث');
  String get stDisconnected => _('Disconnected. Tap the sensor bar to connect.',
      'غير متصل. اضغط على شريط الحساس للاتصال.');

  // Sensor picker (top bar)
  String get sensorNone => _('No sensor selected', 'لا يوجد حساس محدد');
  String get connected => _('Connected', 'متصل');
  String get notConnected => _('Not connected', 'غير متصل');
  String get nearbySensors => _('Sensors nearby', 'الحساسات القريبة');
  String get noNearby => _('No sensors heard yet. Make sure they are on and nearby.',
      'لم يُسمع أي حساس بعد. تأكد من تشغيله وقربه.');
  String get connect => _('Connect', 'اتصال');
  String get disconnect => _('Disconnect', 'قطع الاتصال');
  String get current => _('Current', 'الحالي');
  String get sensorBar => _('Sensor', 'الحساس');
  String get srcSensorOnly => _('Sensor history', 'تاريخ الحساس');
  String get srcAllData => _('Recorded + sensor history', 'المسجّل + تاريخ الحساس');
  String get fullLogHelp => _('Exports the whole log, every reading stored.',
      'يصدّر السجل كاملًا، كل القراءات المخزّنة.');
  String get colDay => _('Day', 'اليوم');
  String get colDate => _('Date', 'التاريخ');
  String get colClock => _('Time', 'الوقت');
  String get allTimes => _('All times (full log)', 'كل الأوقات (السجل كامل)');
  String get custom => _('Custom', 'مخصص');
  String get exportFilterHelp => _(
      'Uses the period and the times below. Remove every time to export all readings in the period.',
      'يستخدم الفترة والأوقات أدناه. احذف كل الأوقات لتصدير كل القراءات في الفترة.');

  // Settings
  String get language => _('Language', 'اللغة');
  String get systemLang => _('Device language', 'لغة الجهاز');
  String get alerts => _('Alerts', 'التنبيهات');
  String get alertsOn => _('Enable alerts', 'تفعيل التنبيهات');
  String get rule => _('Trigger when', 'التنبيه عند');
  String get modeOr => _('OR (either)', 'أو (أيٌّ منهما)');
  String get modeAnd => _('AND (both)', 'و (كلاهما)');
  String get ruleOr =>
      _('Any limit is crossed (OR)', 'تجاوز أي حدّ (أو)');
  String get ruleAnd =>
      _('Both readings are out of range (AND)', 'خروج القراءتين معًا عن الحدود (و)');
  String get minLabel => _('Min', 'الحد الأدنى');
  String get maxLabel => _('Max', 'الحد الأعلى');
  String get off => _('Off', 'غير مفعّل');
  String get cooldown => _('Repeat at most every', 'لا تكرّر التنبيه أكثر من مرة كل');
  String get save => _('Save', 'حفظ');
  String get saved => _('Saved', 'تم الحفظ');
  String get notifBlocked => _('Notifications are blocked for this app',
      'الإشعارات محظورة لهذا التطبيق');
  String get notifBlockedHelp => _(
      'Android is not letting the app show alerts. Open the app settings, tap Notifications and turn them on.',
      'نظام أندرويد لا يسمح للتطبيق بعرض التنبيهات. افتح إعدادات التطبيق ثم اضغط على الإشعارات وفعّلها.');
  String get openSettings => _('Open settings', 'فتح الإعدادات');
  String get checkAgain => _('Check again', 'إعادة الفحص');
  String get testAlert => _('Send test notification', 'إرسال تنبيه تجريبي');
  String get ruleHint => _(
      'Leave a field empty to ignore that limit.',
      'اترك الحقل فارغًا لتجاهل هذا الحد.');

  // Notifications
  String get alertTitle => _('Reading out of range', 'قراءة خارج النطاق');
  String tooHighT(String v, String lim) => ar
      ? 'الحرارة $v°م أعلى من $lim°م'
      : 'Temperature $v°C is above $lim°C';
  String tooLowT(String v, String lim) => ar
      ? 'الحرارة $v°م أقل من $lim°م'
      : 'Temperature $v°C is below $lim°C';
  String tooHighH(String v, String lim) =>
      ar ? 'الرطوبة $v٪ أعلى من $lim٪' : 'Humidity $v% is above $lim%';
  String tooLowH(String v, String lim) =>
      ar ? 'الرطوبة $v٪ أقل من $lim٪' : 'Humidity $v% is below $lim%';
  String get testBody =>
      _('Alerts are working.', 'التنبيهات تعمل بشكل صحيح.');
  String get channelName => _('Sensor alerts', 'تنبيهات الحساس');

  // Polling
  String get polling => _('Update speed', 'سرعة التحديث');
  String get pollRealtime => _('Real-time', 'فوري');
  String get pollRealtimeD => _('Updates the moment the sensor broadcasts (about every second). Uses the most battery.',
      'يتحدّث لحظة بثّ الحساس (تقريبًا كل ثانية). أعلى استهلاك للبطارية.');
  String get pollBalanced => _('Balanced (default)', 'متوازن (الافتراضي)');
  String get pollBalancedD => _('Every few seconds with moderate battery use.',
      'تحديث كل بضع ثوانٍ مع استهلاك معتدل للبطارية.');
  String get pollSaver => _('Battery saver', 'توفير البطارية');
  String get pollSaverD => _('Slower, gentle listening. Best for all-day use.',
      'استماع هادئ وأبطأ. الأنسب للاستخدام طوال اليوم.');
  String get pollCustom => _('Custom interval', 'فترة مخصصة');
  String pollCustomD(int min, int max) => ar
      ? 'يستمع لبضع ثوانٍ كل فترة تحددها (من $min إلى $max ثانية).'
      : 'Listens briefly every interval you set ($min–$max seconds).';
  String get seconds => _('seconds', 'ثانية');
  String get pollNote => _(
      'Update speed only changes how quickly the screen refreshes. The sensor records on its own schedule, and anything missed is downloaded on the next sync.',
      'سرعة التحديث تغيّر فقط سرعة تحديث الشاشة. الحساس يسجّل وفق جدوله الخاص، وأي قراءات فائتة تُنزَّل في المزامنة التالية.');

  // Charts & export
  String get day => _('Day', 'يوم');
  String get month => _('Month', 'شهر');
  String get year => _('Year', 'سنة');
  String get dayD => _('Full log for the day', 'السجل الكامل لليوم');
  String get monthD => _('Selected points', 'النقاط المحددة');
  String get yearD => _('Monthly averages', 'متوسط كل شهر');
  String get tempShort => _('Temp', 'الحرارة');
  String get humShort => _('Humidity', 'الرطوبة');
  String get noDataRange => _('No data in this period', 'لا توجد بيانات في هذه الفترة');
  String get export => _('Export', 'تصدير');
  String get exportPoints => _('Export selected times', 'تصدير أوقات محددة');
  String get timesHint => _(
      'One time per line, e.g. 2026-11-21 14:30',
      'وقت في كل سطر، مثال: 2026-11-21 14:30');
  String get formatCsv => _('CSV', 'CSV');
  String get formatXlsx => _('Excel', 'إكسل');
  String get exportAll => _('Export all data', 'تصدير كل البيانات');
  String get colTimeAll => _('Time', 'الوقت');
  String get colSource => _('Source', 'المصدر');
  String get srcApp => _('App (live)', 'التطبيق (مباشر)');
  String get srcSensor => _('Sensor memory', 'ذاكرة الحساس');
  String get colTime => _('Requested time', 'الوقت المطلوب');
  String get colFound => _('Actual time', 'الوقت الفعلي');
  String get colTemp => _('Temperature °C', 'الحرارة °م');
  String get colHum => _('Humidity %', 'الرطوبة %');
  String get colNote => _('Note', 'ملاحظة');
  String get noteExact => _('', '');
  String noteNearest(String diff, bool after) => ar
      ? 'لا توجد قراءة في هذا الوقت، أقرب قراءة ${after ? 'بعده' : 'قبله'} بـ $diff'
      : 'No exact reading — nearest is $diff ${after ? 'after' : 'before'}';
  String get noteNoData => _('No data available', 'لا توجد بيانات');
  String get badLine => _('Could not read this time', 'تعذّرت قراءة هذا الوقت');
  String get shareFailed => _('Export failed', 'فشل التصدير');
  String get tapToExport => _('Parsed times', 'الأوقات المقروءة');
  String get point => _('Reading', 'قراءة');
}
