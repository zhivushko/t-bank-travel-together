abstract final class AppStrings {
  static const appTitle = 'Путешествуем вместе';
  static const demoAppTitle = 'Т-Путешествия';
  static const cancel = 'Отмена';
  static const back = 'Назад';
  static const save = 'Сохранить';
  static const saving = 'Сохраняем…';
  static const retry = 'Повторить';
  static const edit = 'Редактировать';
  static const delete = 'Удалить';
  static const memberFallback = 'Участник';
  static const you = 'Вы';
  static const currencySuffix = '₽';

  static String serverError(int statusCode) => 'Ошибка сервера ($statusCode)';
  static const timeoutError = 'Сервер не ответил вовремя';
  static const connectionError = 'Не удалось подключиться к серверу';
  static const invalidServerResponse = 'Некорректный ответ сервера';
  static const networkTimeoutError = 'Превышено время ожидания ответа сервера';
  static const invalidServerFormat = 'Некорректный формат ответа сервера';
  static String networkUnavailable(String details) =>
      'Нет подключения к сети: $details';
  static String networkError(String details) => 'Ошибка сети: $details';

  static const loginTitle = 'Вход';
  static const phoneLabel = 'Номер телефона';
  static const phoneInvalid = 'Введите номер в формате +7XXXXXXXXXX';
  static const nameLabel = 'Имя';
  static const nameEmpty = 'Введите имя';
  static const nameTooShort = 'Введите не менее двух символов';
  static const nameInvalidChars =
      'Начните имя с буквы. Допустимы буквы, пробелы, дефис, точка и апостроф';
  static const signIn = 'Войти';
  static const signingIn = 'Входим…';
  static const logout = 'Выйти';

  static const myTripsTitle = 'Мои поездки';
  static const tripsEmpty = 'Создайте поездку или вступите по приглашению.';
  static const tripCompleted = 'Завершена';
  static const tripArchived = 'В архиве';
  static const createTrip = 'Создать поездку';
  static const joinByCode = 'Вступить по коду';
  static const joinTripTitle = 'Вступить в поездку';
  static const newTripTitle = 'Новая поездка';
  static const codeOrLinkLabel = 'Код или ссылка';
  static const titleLabel = 'Название';
  static const descriptionLabel = 'Описание';
  static const enterCodeOrLink = 'Введите код или ссылку t-travel.app';
  static const enterTitle = 'Введите название';
  static const joinAction = 'Вступить';
  static const createAction = 'Создать';
  static String tripMembersAndSpent(int membersCount, String spent) =>
      'Участников $membersCount · Траты $spent';

  static const tripFallbackTitle = 'Поездка';
  static const tripResultsTitle = 'Итоги поездки';
  static const refreshTrip = 'Обновить поездку';
  static const tabOverview = 'Обзор';
  static const tabResults = 'Итоги';
  static const tabPlan = 'План поездки';
  static const totalSpentLabel = 'Всего потрачено';
  static const tripCompletedFull = 'Поездка завершена';
  static const tripArchivedFull = 'Поездка в архиве';
  static String shareInviteLabel(String code) =>
      'Поделиться приглашением · $code';
  static String shareInviteText(String title, Uri link) =>
      'Приглашение в поездку «$title»\n$link';
  static const membersTitle = 'Участники';
  static const roleOrganizer = 'Организатор';
  static const roleMember = 'Участник';
  static const completeTripConfirmTitle = 'Завершить поездку?';
  static const completeAction = 'Завершить';
  static const completingTrip = 'Завершаем…';
  static const completeTrip = 'Завершить поездку';
  static const completeTripBlocker =
      'Для завершения закройте долги, споры и ожидающие переводы.';

  static const zeroBalance = 'Баланс 0 ₽';
  static String owedToYou(String amount) => 'Вам должны $amount';
  static String youOwe(String amount) => 'Вы должны $amount';

  static const linkExpenseTitle = 'Привязать расход';
  static const moveLinkSuffix = ' (перенести связь)';
  static const planLoadError = 'Не удалось загрузить план или расходы';
  static const addEvent = 'Добавить событие';
  static const planEmpty = 'В плане пока нет событий';
  static String plannedCost(String amount) => 'По плану $amount';
  static String deleteEventTitle(String title) => 'Удалить «$title»?';
  static const newEventTitle = 'Новое событие';
  static const editEventTitle = 'Редактировать событие';
  static const noteLabel = 'Заметка';
  static const plannedCostLabel = 'Плановая стоимость, ₽';
  static const invalidPlannedCost = 'Введите сумму от 0 до 21 474 836,47 ₽';
  static const pickDateTime = 'Выбрать дату и время';

  static const categoryFood = 'Еда';
  static const categoryHousing = 'Жильё';
  static const categoryTransport = 'Транспорт';
  static const categoryServices = 'Услуги';
  static const categoryTickets = 'Билеты';
  static const categoryEntertainment = 'Развлечения';
  static const categoryOther = 'Другое';

  static const splitEqual = 'Поровну';
  static const splitExact = 'Точные суммы';

  static const disputeOpen = 'Открыт';
  static const disputeResolved = 'Урегулирован';
  static const disputeCancelled = 'Отменён';

  static const filterAll = 'Все';
  static const expensesTotalTitle = 'Итоговые расходы';
  static const groupExpensesTitle = 'Расходы группы';
  static const disputedBadge = '⚠️ Спорный расход';
  static String disputedCountBadge(int count) => '⚠️ Споров: $count';
  static const pendingSyncBadge = 'Ожидает отправки';
  static const receiptChip = 'Чек';
  static const offlineSyncing = 'Синхронизация оффлайн-очереди...';
  static String offlineQueueCount(int count) => 'Вы оффлайн • В очереди: $count';
  static const offlineModeHint = 'Вы оффлайн • Изменения сохранятся локально';
  static String pendingQueueCount(int count) => 'Ожидают отправки: $count';
  static const sendNow = 'Отправить';
  static const emptyCategoryExpenses = 'В этой категории пока нет трат';
  static const emptyExpenses = 'Пока нет расходов';
  static const emptyCategoryHint =
      'Попробуйте выбрать другую категорию или сбросить фильтр.';
  static const emptyExpensesHint =
      'Добавьте первую трату поездки, чтобы распределить её между участниками.';
  static const showAllExpenses = 'Показать все расходы';
  static const addExpense = 'Добавить расход';

  static String pluralizeExpenses(int count) {
    final mod100 = count % 100;
    final mod10 = count % 10;
    if (mod100 >= 11 && mod100 <= 14) return '$count трат';
    if (mod10 == 1) return '$count трата';
    if (mod10 >= 2 && mod10 <= 4) return '$count траты';
    return '$count трат';
  }

  static const expenseDetailsTitle = 'Детали расхода';
  static const disputeExpenseAction = 'Оспорить расход';
  static const disputeReasonTitle = 'Причина спора';
  static const disputeReasonHint =
      'Например: сумма в чеке меньше или я не участвовал в этой трате';
  static const disputeReasonEmpty = 'Опишите причину спора';
  static const disputeReasonTooShort = 'Укажите более подробную причину';
  static const openDisputeAction = 'Открыть спор';
  static const expenseLabel = 'Расход';
  static const disputeOpened = 'Спор открыт';
  static const disputeQueued = 'Спор сохранён в оффлайн-очередь';
  static const disputeResolvedMessage = 'Спор урегулирован';
  static const disputeCancelledMessage = 'Спор отменён';
  static const resolveDisputeTitle = 'Урегулировать спор?';
  static const cancelDisputeTitle = 'Отменить спор?';
  static const resolutionCommentHint = 'Комментарий к решению (необязательно)';
  static const resolveAction = 'Урегулировать';
  static const cancelDisputeAction = 'Отменить спор';
  static String openDisputesBanner(int count) =>
      count > 0 ? 'Спорный расход • Открытых споров: $count' : 'Спорный расход';
  static const offlineExpenseNotice =
      'Расход в оффлайн-очереди и будет отправлен при появлении сети';
  static const receiptTitle = 'Чек';
  static const noReceiptAttached = 'Чек не прикреплён';
  static const sharesTitle = 'Доли участников';
  static const payerTag = 'Плательщик';
  static String disputesCountTitle(int count) => 'Споры ($count)';
  static const noDisputes = 'По этому расходу споров нет.';
  static String resolutionLine(String comment) => 'Решение: $comment';
  static String paidBySubtitle(String category, String date, String payer) =>
      '$category • $date • Оплатил: $payer';

  static const newExpenseTitle = 'Новый расход';
  static const editExpenseTitle = 'Редактировать расход';
  static const saveChanges = 'Сохранить изменения';
  static const amountLabel = 'Сумма, ₽';
  static const amountMustBePositive = 'Введите сумму больше 0';
  static const expenseTitleLabel = 'Название расхода';
  static const expenseTitleHint = 'Например: Отель или Ужин';
  static const enterExpenseTitle = 'Введите название расхода';
  static const takePhoto = 'Сделать фото';
  static const chooseFromGallery = 'Выбрать из галереи';
  static const receiptSavedOffline =
      'Чек сохранён локально и загрузится при появлении сети';
  static const uploadingReceipt = 'Загрузка чека...';
  static const receiptUploaded = 'Чек загружен';
  static const receiptSelectedLocally = 'Чек выбран локально';
  static const attachReceiptPhoto = 'Прикрепить фото чека';
  static const tapToReplacePhoto = 'Нажмите, чтобы заменить фото';
  static const cameraOrGallery = 'Камера или галерея';
  static const removeReceiptTooltip = 'Удалить чек';
  static const whoPaid = 'Кто оплатил';
  static const payerLabel = 'Плательщик';
  static const planEventLabel = 'Событие плана';
  static const noPlanEvent = 'Без привязки';
  static const dateLabel = 'Дата';
  static const selectAtLeastOneParticipant = 'Выберите хотя бы одного участника';
  static const couldNotComputeShares = 'Не удалось рассчитать доли участников';
  static const splitAmountGreaterThanZero = 'Укажите сумму расхода больше 0 ₽';
  static const negativeShareError = 'Доля участника не может быть отрицательной';
  static const atLeastOneShareError =
      'Укажите долю хотя бы для одного участника';
  static String invalidParticipantShare(String name) =>
      'Некорректная сумма у участника $name';
  static String remainingToDistribute(String amount) =>
      'Осталось распределить: $amount';
  static String overAllocatedBy(String amount) =>
      'Превышение суммы на: $amount';
  static const exactSplitComplete = 'Сумма распределена полностью';
  static const uploadEmptyUrlError = 'Сервер не вернул URL загруженного чека';
  static const missingServerExpenseIdError =
      'Не найден серверный ID расхода для обновления';
  static const waitingParentExpenseSync =
      'Ожидается синхронизация родительского расхода';
  static const waitingDisputeSync =
      'Ожидается синхронизация спора перед закрытием';

  static const bankTbank = 'Т-Банк';
  static const bankSber = 'Сбер';
  static const bankGpb = 'Газпромбанк';
  static const transferPending = 'Ожидает';
  static const transferMarkedPaid = 'Отмечен переведённым';
  static const transferConfirmed = 'Подтверждён';
  static const transferRejected = 'Отклонён';

  static const balancesMembersSection = 'Сводка по участникам';
  static const balancesNoData = 'Пока нет данных по балансам';
  static const balancesSuggestionsSection = 'Кому и сколько перевести';
  static const balancesAllSettled = 'Все долги уже урегулированы';
  static const balancesTransfersSection = 'Переводы';
  static const balancesNoTransfers = 'Переводов пока не было';
  static String memberPaidAndOwed(String paid, String owed) =>
      'Оплатил: $paid • Должен: $owed';
  static const transferButton = 'Перевести';
  static const remindButton = 'Напомнить';
  static const remindingButton = 'Отправка...';
  static const confirmButton = 'Подтвердить';
  static const rejectButton = 'Отклонить';
  static const transferMarkedSuccess = 'Перевод отмечен как выполненный';
  static String reminderSent(String name) => 'Напоминание отправлено $name';
  static const sendError = 'Ошибка отправки';
  static const transferScreenTitle = 'Перевод участнику';
  static const transferMarkError = 'Не удалось отметить перевод';
  static const bankForTransfer = 'Банк для перевода';
  static const stickerForTransfer = 'Стикер к переводу';
  static const commentLabel = 'Комментарий';
  static const transferCommentHint = 'Например: за жильё и билеты';
  static String markAsTransferred(String sticker) =>
      'Отметить как переведено $sticker';
  static const transferRecipient = 'Получатель';
  static const transferAmount = 'Сумма перевода';
  static const transferNotFound = 'Перевод не найден';
  static String balancesLoadError(Object error) =>
      'Не удалось загрузить балансы: $error';
  static String remindError(Object error) =>
      'Не удалось отправить напоминание: $error';
  static String createTransferError(Object error) =>
      'Не удалось создать перевод: $error';
  static String updateTransferError(Object error) =>
      'Не удалось обновить перевод: $error';

  static const notificationsTitle = 'Уведомления';
  static const markAllAsRead = 'Прочитать все';
  static const notificationsEmpty = 'Уведомлений пока нет';
  static const openLink = 'Открыть →';
  static String notificationsLoadError(Object error) =>
      'Не удалось загрузить уведомления: $error';

  static const demoTripTitle = 'Сочи';
  static const demoTripSubtitle = '14 — 20 мая • 4 участника';
  static const demoOnline = 'Онлайн';
  static const demoOffline = 'Оффлайн';
  static const demoQuickLogin = 'Демо-вход без сервера';
  static const serverConfigButton = 'Настроить адрес сервера (BASE_URL)';
  static const serverConfigTitle = 'Адрес сервера API';
  static const serverConfigHint = 'https://xxxx-xxxx.trycloudflare.com';
  static const serverConfigHelper =
      'Укажите ссылку Cloudflare Tunnel или оставьте пустым для демо-режима.';
  static const serverConfigInvalid =
      'Введите корректный URL (например https://xxxx.trycloudflare.com)';
  static const serverModeDemo = 'Режим: демо (без сервера)';
  static String serverModeRemote(String url) => 'Сервер: $url';
  static const tripActiveBadge = 'Активна';
  static const tabExpenses = 'Расходы';
  static const tabBalances = 'Баланс';
  static const tabExpensesEmptyNoRepo = 'Расходы пока не загружены';
  static const tabBalancesEmptyNoRepo = 'Балансы пока не загружены';
  static const demoTabExpenses = 'Расходы';
  static const demoTabBalances = 'Баланс';
  static const demoTabPlan = 'План';
  static const demoBalancesTitle = 'Баланс участников';
  static const demoBalancesSubtitle =
      'Экран взаиморасчётов подключается из другой фичи';
  static const demoPlanTitle = 'План поездки';
  static const demoPlanSubtitle =
      'События плана доступны при привязке в расходах';
}
