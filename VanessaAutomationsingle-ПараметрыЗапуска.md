# VanessaAutomationsingle — входящие параметры запуска

Документ описывает входные параметры внешней обработки **VanessaAutomationsingle** (проект `VA`), которые она читает при старте, и то, как ими воспользоваться для пакетного (командного) прогона: загрузка пакета `.feature` и автоматический запуск клиента в режиме `/TESTCLIENT`.

Составлено по исходному коду обработки (EDT-проект VA), а не по внешней документации.

## 1. Где в коде читаются параметры

| Что | Модуль | Что делает |
|---|---|---|
| Строка параметров запуска | `Forms/ОбщегоНазначенияVA/Module.bsl` | `ПолучитьСтруктуруПараметров()` — разбор строки из `/C` |
| Значение параметра | `Forms/ОбщегоНазначенияVA/Module.bsl` | `ЗначениеПараметраЗапуска()` — приоритет источников (см. §3) |
| Преобразование строки | `Forms/ОбщегоНазначенияVA/Module.bsl` | `ЗначениеСтрокиВБулево()` |
| Соответствие имён RU/EN | `Forms/УправляемаяФорма/Module.bsl` | `ИменаКлючейОбщихНастроек()` — таблица «Русское имя ↔ Английский алиас» |
| Реестр команд | `Forms/ОбщегоНазначенияVA/Module.bsl` | `КоллекцияКомандЗапуска()` — тот же реестр в виде структуры |
| Полный набор настроек и значения по умолчанию | `ObjectModule.bsl` | `СтруктураОбщихНастроек()` |
| Точка входа | `Forms/ЧтениеПараметровПриОткрытии/Module.bsl` | форма по умолчанию (`defaultForm`), `ПриОткрытии` |
| Режим без открытия формы | `Forms/УправляемаяФорма/Module.bsl` | `ВыполнитьСценарииСЧтениемПараметровИзКоманднойСтроки()` |
| Перезапуск в режиме менеджера | `Forms/УправляемаяФорма/Module.bsl` | `ПерезапускВРежимеТестМенеджер()` |

## 2. Формат строки параметров

Параметры передаются платформенным ключом `/C` (или через файл `VAParams`, §3).

- Разделитель параметров — `;`.
- Форма записи — `Имя=Значение`. Параметр без `=` трактуется как булево `Истина` (то есть `StartFeaturePlayer` и `StartFeaturePlayer=1` равнозначны).
- Регистр имени: сначала ищется точное совпадение, затем совпадение в верхнем регистре (`ПолучитьЗначениеПараметра`).
- Значения: строки `истина/1/true` → Истина, `ложь/0/false` → Ложь, остальное — строка без пробелов по краям. Массивы в командной строке передаются строкой через запятую, в JSON-файле — массивом.
- Экранирование: если строка содержит одновременно `{` и `[` (JSON внутри `/C`), последовательность `\;` защищается от разбиения по разделителю, а служебные символы снимаются `УбратьЭкранированиеСпецСимволовПараметрЗапуска()`.

**Осторожно с кавычками.** Внутри `/C` кавычки JSON-структур нужно удваивать (`""Имя""`). Для сложных значений (таблица клиентов, вложенные структуры) надёжнее передавать их файлом `VAParams`, а в `/C` оставить только простые флаги и пути.

## 3. Приоритет источников значения

`ЗначениеПараметраЗапуска()` (ОбщегоНазначенияVA) ищет значение в таком порядке:

1. **Переменные среды**: `VANESSA_<алиас>` (регистр не важен), например `VANESSA_featurepath`. Отладочная форма: `Vanessa_Test_Environment_Variable_<алиас>` прямо в строке `/C`.
2. **Строка `/C`** (ПараметрЗапуска).
3. **Файл настроек** из параметра `VAParams` (устаревшее имя — `VBParams`) — JSON, читается `ПрочитатьОбщиеНастройкиИзФайла()`, опечатки имён исправляются `ОбработкаИсправленныхОпечатокПараметровЗапуска()`.
4. Значение по умолчанию из кода.

То есть переменная среды перекрывает `/C`, а `/C` перекрывает файл.

## 4. Режимы запуска: `/TESTMANAGER` и `/TESTCLIENT`

- **`/TESTMANAGER`** — режим менеджера тестирования. VA в этом режиме исполняет сценарии и сама поднимает клиентов тестирования. Если обработка открыта как внешняя, перезапуск в менеджер делается так (`ПерезапускВРежимеТестМенеджер`):
  `ЗавершитьРаботуСистемы(Истина, Истина, "/TESTMANAGER /Execute ""<путь к epf>""");`
- **`/TESTCLIENT`** — режим клиента тестирования, которым управляет менеджер. VA запускает его командой вида
  `ENTERPRISE <база> [/debug ...] /TESTCLIENT -TPort <порт> <доп.параметры>`
  (`УправляемаяФорма`, формирование строки запуска тест-клиента). При запуске менеджера из командной строки в строку клиента добавляется `/CTemp`, чтобы параметры `/C` менеджера не «уехали» в тест-клиент.

Практическое следствие: тест-клиент нужно поднимать **раньше** менеджера (или дать менеджеру поднять его самому через таблицу клиентов) — иначе первый сценарий падает с «Клиент тестирования не подключен».

### Параметры формы (не из `/C`)

Форма `ЧтениеПараметровПриОткрытии` дополнительно принимает параметры открытия формы: `РежимСамотестирования`, `ИнициализироватьVanessaEditorПринудительно`.

Из строки `/C` в этой форме читаются: `ShowMainForm`, `SPPR`, `StartFeaturePlayer`, `UseEditor`.

Логика: если `StartFeaturePlayer` задан и при этом не заданы `SPPR`/`ShowMainForm`, главная форма **не открывается**, сразу вызывается `ВыполнитьСценарииСЧтениемПараметровИзКоманднойСтроки()` — это и есть headless-прогон.

## 5. Минимальный набор для пакетного прогона пакета `.feature`

| Параметр (RU) | Алиас (EN) | Значение | Назначение |
|---|---|---|---|
| `StartFeaturePlayer` | `startfeatureplayer` | `1` | Не открывать главную форму, сразу выполнять сценарии |
| `КаталогФич` | `featurepath` | путь к каталогу с `.feature` | Откуда брать пакет тестов |
| `СписокФичДляВыполнения` | `FeaturesToRun` | список через запятую | Сузить пакет до конкретных файлов |
| `СписокСценариевДляВыполнения` | `scenariofilter` | список через запятую | Фильтр по именам сценариев |
| `СписокТеговОтбор` / `СписокТеговИсключение` | `filtertags` / `ignoretags` | список тегов | Отбор/исключение по тегам Gherkin |
| `КлиентыТестирования` | `testclienttable` | JSON-массив (см. §6) | Какие клиенты поднять в `/TESTCLIENT` |
| `ТаймаутЗапуска1С` | `testclienttimeout` | сек, по умолчанию 25 | Ожидание подключения клиента |
| `ДиапазонПортовTestclient` | `testclientports` | напр. `45000-45999` | Порты для `-TPort` |
| `ВыполнитьСценарии` | `vanessarun` | `1` | Запустить сценарии |
| `ЗакрытьTestClientПослеЗапускаСценариев` | `closetestclient` | `1` | Погасить клиента после прогона |
| `ЗакрыватьКлиентТестированияПринудительно` | `forceclosetestclient` | `1` | Снимать зависший клиент |
| `ЗавершитьРаботуСистемы` | `vanessashutdown` | `1` | Закрыть менеджер по завершении |
| `ВыгружатьСтатусВыполненияСценариевВФайл` | `createlogs` | `1` | Писать статус прогона в файл |
| `ПутьКФайлуДляВыгрузкиСтатусаВыполненияСценариев` | `logpath` | путь к файлу | Куда писать статус |
| `ДелатьОтчетВФорматеjUnit` | `junitcreatereport` | `1` | Отчёт JUnit для CI |
| `КаталогВыгрузкиJUnit` | `junitpath` | каталог | Куда писать JUnit |
| `ВыгрузитьPIDTestManager` | `returnpidoftestmanager` | `1` | Отдать PID менеджера в файл |
| `ИмяФайлаPIDTestManager` | `filenamepidtestmanager` | путь к файлу | Куда писать PID |
| `ЗагрузкаФичПриОткрытии` | `DownloadFeaturesOpen` | `Загружать` | Поведение при открытии |
| `ИспользоватьРедакторVanessaEditor` | `usevanessaeditor` | `0` | Не поднимать редактор в прогоне |
| `VAParams` | — | путь к JSON | Все настройки файлом вместо длинного `/C` |
| `ДополнительныеПараметры` | `dopparams` | JSON | Доп. параметры, передаваемые в клиент |

## 6. Таблица клиентов тестирования (`КлиентыТестирования` / `testclienttable`)

JSON-массив структур; поля (RU-имя и алиас читаются одинаково):

| Поле (RU) | Алиас (EN) | Смысл |
|---|---|---|
| `Имя` | `Name` | Имя клиента в VA (по нему ищется строка) |
| `Синоним` | `Synonym` | Отображаемое имя |
| `ТипКлиента` | `ClientType` | Тип клиента: `Тонкий`, `Толстый`, `Web`, `ОбычноеПриложение` (в коде также встречаются мобильные типы) |
| `ПутьКИнфобазе` | `PathToInfobase` | Строка соединения базы клиента |
| `ПортЗапускаТестКлиента` | `PortTestClient` | Порт `-TPort` (проверяется на занятость, при занятости подбирается из диапазона) |
| `ДопПараметры` | `AddItionalParameters` | Доп. ключи платформы для клиента (`/N`, `/P`, `/L` и т. п.) |
| `ИмяКомпьютера` | `ComputerName` | Компьютер, на котором поднимать клиента |
| `АктивизироватьСтроку` | `ActivateString` | Делать строку текущей после загрузки |

В `ПутьКИнфобазе` и `ДопПараметры` поддерживаются подстановки каталога проекта/инструментов (`ОбработатьСпецсимволовПриЧтенииНастроек`).

## 7. Примеры

### 7.1 Файл настроек `VAParams` (рекомендуется для сложных значений)

```json
{
  "StartFeaturePlayer": true,
  "КаталогФич": "C:\\features\\smoke",
  "КлиентыТестирования": [
    {
      "Имя": "Клиент1",
      "ТипКлиента": "Тонкий",
      "ПутьКИнфобазе": "File=C:\\base",
      "ПортЗапускаТестКлиента": 48100,
      "ДопПараметры": "/N"Администратор" /P"""
    }
  ],
  "ВыполнитьСценарии": true,
  "ЗакрытьTestClientПослеЗапускаСценариев": true,
  "ЗавершитьРаботуСистемы": true,
  "ВыгружатьСтатусВыполненияСценариевВФайл": true,
  "ПутьКФайлуДляВыгрузкиСтатусаВыполненияСценариев": "C:\\va\\BuildStatus.log",
  "ДелатьОтчетВФорматеjUnit": true,
  "КаталогВыгрузкиJUnit": "C:\\va\\junit"
}
```

### 7.2 Менеджер с файлом настроек

```bat
"C:\Program Files\1cv8\8.3.27.1719\bin\1cv8.exe" ENTERPRISE ^
  /IBName"UT_Test" /N"Администратор" /P"" ^
  /TESTMANAGER /Execute"C:\va\VanessaAutomationsingle.epf" ^
  /C"VAParams=C:\va\VAParams.json"
```

### 7.3 Клиент тестирования вручную (поднимать до менеджера)

```bat
"C:\Program Files\1cv8\8.3.27.1719\bin\1cv8.exe" ENTERPRISE ^
  /IBName"UT_Test" /N"Администратор" /P"" ^
  /TESTCLIENT -TPort 48100
```

### 7.4 Простые флаги прямо в `/C`

```bat
/C"StartFeaturePlayer=1;КаталогФич=C:\features\smoke;ТаймаутЗапуска1С=60;ВыгружатьСтатусВыполненияСценариевВФайл=1;ПутьКФайлуДляВыгрузкиСтатусаВыполненияСценариев=C:\va\BuildStatus.log"
```

## 8. Полный справочник параметров

Ниже — полный список имён, которые обработка знает: русское имя и его английский алиас (оба варианта распознаются). Источник — `ИменаКлючейОбщихНастроек()` (`Forms/УправляемаяФорма/Module.bsl`) и `КоллекцияКомандЗапуска()` (`Forms/ОбщегоНазначенияVA/Module.bsl`).

Всего имён: **353**.

| Имя (RU) | Алиас (EN) |
|---|---|
| StartFeaturePlayer | startfeatureplayer |
| АдресОтладчика | testclientdebugaddress |
| АктивизироватьСтроку | ActivateString |
| БезопасноеВыполнениеШагов | safeexecutionofsteps |
| ВерсияVA | VersionVA |
| ГенерироватьУФ | GenerateUF |
| СоздаватьОбластиПриГенерацииКода | CreateRegionsOnCodeGeneration |
| ВыводитьТекстМодуляВместоПерегенерацииEPF | OutputModuleTextInsteadOfRegeneratingEPF |
| ВерсияПлатформыДляГенерацииEPF | platformversiongenerateepf |
| ВыводитьВЛогВыполнениеШагов | logstepstotext |
| ОставлятьТолькоПоследнююИтерациюЦикла | keeponlylastloopiteration |
| ПодробныйЛогВыполненияСценариев | fulllog |
| ВыводитьЛогВКонсоль | outputloginconsole |
| МаскироватьПарольВЛоге | maskpwdinlog |
| МаскируемыеПеременные | maskedvars |
| ИспользоватьПарсерGherkinИзКомпонентыVanessaExt | usethegherkinparserfromthevanessaextaddin |
| ПоискФайловСПомощьюКомпонентыVanessaExt | SearchingForFilesUsingTheVanessaExtComponent |
| ЗвуковоеОповещениеПриОкончанииВыполненияСценария | soundnotificationwhenscriptends |
| ПоказыватьОкноОстановкиВыполненияСценария | ShowWindowForStoppingScriptExecution |
| ПоказыватьОкноОстановкиЗаписиДействийПользователя | ShowWindowToStopRecordingUserActions |
| УбиратьПробелПередЗвездочкойВЗаголовкеОкна | removespacebeforestarinwindowtitle |
| ИспользоватьДляОстановкиВыполненияСценарияФайл | UseAFileToStopScriptExecution |
| МаксимальноеКоличествоУпавшихСценариев | MaxFailedScenariosCount |
| РазрешеноЗапускатьТолькоОдинКлиентТестирования | OnlyOneTestClientAllowedToRun |
| ПроверкаСерверныхВызововВОбработчикахСобытий | CheckingServerCallsInEventHandlers |
| ОтображатьЗакладкиСверху | showbookmarkstop |
| ПоказыватьРазличияВРедактореОтдельно | showdifferencesineditorseparately |
| ВыгружатьСтатусВыполненияСценариевВФайл | createlogs |
| ВыгрузитьPIDTestManager | returnpidoftestmanager |
| ВыполнениеСценариев | RunningScripts |
| ВыполнитьСценарии | vanessarun |
| ВыполнитьСценарииСТекущегоШага | vanessarunfromthisstep |
| ВыполнятьШагиАсинхронно | makestepsasync |
| ДанныеАллюрМеток | DataAllureMarks |
| НастройкиДругогоДвижкаTTS | SettingsOtherEngineTTS |
| ДанныеКлиентовТестирования | datatestclients |
| ДелатьЛогВыполненияСценариевВЖР | logtogr |
| ДелатьЛогВыполненияСценариевВТекстовыйФайл | logtotext |
| ДелатьЛогОшибокВТекстовыйФайл | logerrorstotext |
| ДелатьОтчетВоВнутреннемФормате | simplereport |
| ДелатьОтчетВФорматеCucumberJson | cucumbercreatereport |
| ДелатьОтчетВФорматеjUnit | junitcreatereport |
| ДелатьОтчетВФорматеАллюр | allurecreatereport |
| ОбъединятьПримерыСтруктурыСценарияВAllure | MergeScenarioOutlineExamplesInAllure |
| ДелатьОтчетВФорматеСППР | ModelingCreateReport |
| ДелатьСкриншотПриВозникновенииОшибки | onerrorscreenshot |
| ДелатьСообщенияТранслитом | translatemassage |
| ДиапазонПортовTestclient | testclientports |
| ЗакрыватьКлиентТестированияПринудительно | forceclosetestclient |
| ОпределятьРеальныйПортНаКоторомЗапустилсяКлиентТестирования | DetermineTheRealPortOnWhichTheTestingClientWasLaunched |
| ПутьКadb | PathToadb |
| ПовторноЗапускатьСеансКлиентаТестированияПриПодключенииЕслиНеНайденЕгоПроцесс | starttestclientsessionagainonconnectionifitsprocessisnotfound |
| ИнтервалЗапускаПроцессаКлиентаТестирования | testclientprocessstartinterval |
| КаталогФайловВыводаСлужебныхСообщений | DirectoryFilesOutputServiceMessages |
| МодальноеОкноПриЗапускеКлиентаТестированияЭтоОшибка | modalwindowwhenstartingtestclientiserror |
| ОтключитьЗапускРеглЗаданийВФайловойБазе | DisableScheduledJobsExecutionForFileInfobase |
| ДополнительныеПараметрыЗапускаКлиентаТестирования | AdditionalParametersForLaunchingTheTestingClient |
| ВычислятьВыраженияВФигурныхСкобках | EvaluateExpressionsInCurlyBraces |
| ТаймаутПередПринудительнымЗакрытиемКлиентаТестирования | timeoutbeforeforciblyclosingtestclient |
| ДобавлятьКИмениСценарияУсловияВыгрузки | addtofeaturefilter |
| ЗаписыватьВидеоВыполненияТестов | recordtestrunvideo |
| КоличествоКадровВидеоВыполненияТестов | thenumberofframesofvideotestsession |
| КомандаЗаписиВидеоВыполненияТестов | testrecordingvideocommand |
| КаталогДляЗаписиВидеоВыполненияТестов | directoryforrecordingvideotestexecution |
| ДобавлятьПриНакликиванииМетаИнформацию | addmetainformationclicking |
| ДопПараметры | AddItionalParameters |
| ДополнительныеПараметры | dopparams |
| ЗавершитьРаботуСистемы | vanessashutdown |
| ЗагрузитьСценарии | loadscenarios |
| ЗагрузкаФичПриОткрытии | DownloadFeaturesOpen |
| ЗакрытьTestClientПослеЗапускаСценариев | closetestclient |
| ЗаписьВидео | VideoRecording |
| ЗаписьВидео1СЛогин | 1CttsLogin |
| ЗаписьВидео1СПароль | 1CttsPassword |
| ЗаписьВидео1СГолос | 1CttsVoice |
| ЗаписьВидео1ССкоростьРечи | 1CttsSpeed |
| ЗаписьВидеоYandexTTSOauthToken | yandexttsoauthtoken |
| ЗаписьВидеоYandexTTSГолос | yandexttsvoice |
| ЗаписьВидеоYandexTTSИдентификаторКаталога | yandexttsfolderId |
| ЗаписьВидеоYandexTTSApiKey | yandexttsapikey |
| ЗаписьВидеоYandexTTSСкорость | yandexttsspeed |
| ЗаписьВидеоYandexTTSЭмоция | yandexttsemotion |
| ЗаписьВидеоYandexTTSЯзык | yandexttslanguage |
| ЗаписьВидеоYandexTTSВариантЗапроса | yandexttsquerytype |
| ЗаписьВидеоAmazonГолос | amazonttsvoice |
| ЗаписьВидеоAmazonДвижок | amazonttsengine |
| ЗаписьВидеоAmazonЯзык | amazonttslanguage |
| ЗаписьВидеоAmazonРегион | amazonttsregion |
| ЗаписьВидеоAmazonКлючДоступа | amazonttskey |
| ЗаписьВидеоAmazonСекретныйКлюч | amazonttssecretkey |
| ЗаписьВидеоСберTTSClientID | sberttsclientid |
| ЗаписьВидеоСберTTSClientSecret | sberttsclientsecret |
| ЗаписьВидеоСберTTSГолос | sberttsvoice |
| ЗаписьВидеоГромкостьМузыки | musicvolume |
| ЗаписьВидеоГруппаШаговКакШаг | groupofstepsasastep |
| ЗаписьВидеоДелатьНаложениеTTS | dotts |
| ЗаписьВидеоДобавитьМузыкуКСлайдуЗаголовок | addmusictofeaturetitleslide |
| ЗаписьВидеоДобавитьМузыкуКСлайдуФинал | addmusictofinalslide |
| ЗаписьВидеоДобавлятьСубтитры | addsubtitles |
| ЗаписьВидеоЗаменитьСлайдЗаголовок | changefeaturetitleslide |
| ЗаписьВидеоЗаменитьСлайдФинал | changefinalslide |
| ЗаписьВидеоИмяTTS | ttsvoice |
| ЗаписьВидеоКаталогДляВременныхФайлов | tempfolderforvideo |
| ЗаписьВидеоКаталогМузыки | musicpath |
| ЗаписьВидеоКоличествоКадров | fps |
| ЗаписьВидеоКомандаConvert | convertcomand |
| ЗаписьВидеоКомандаFfmpeg | ffmpegcomand |
| ЗаписьВидеоКомандаНачатьЗаписьВидео | comandrecvideo |
| ЗаписьВидеоКэшВидеоВставок | videocachepath |
| ЗаписьВидеоКэшироватьВидеоВставки | cachevideo |
| ЗаписьВидеоКэшироватьФайлыTTS | cachettsfiles |
| ЗаписьВидеоКэшФайловTTS | ttsfilescache |
| ЗаписьВидеоОтключитьМасштабированиеШаговПоВремени | disablescalingofsteps |
| ЗаписьВидеоОтключитьСлайдСЗаголовкомФичи | turnofffeaturetitleslide |
| ЗаписьВидеоОтключитьСлайдСценария | turnoffscenarioslide |
| ЗаписьВидеоОтключитьСлайдФинал | turnofffinalslide |
| ЗаписьВидеоПеремещатьКурсорМышкиКАктивномуЭлементуФормы | movemouse |
| ЗаписьВидеоПодсвечиватьАктивныеЭлементыФорм | showframe |
| ЗаписьВидеоПодсвечиватьНажатияМышки | highlightmouseclicks |
| ЗаписьВидеоПроцентУскорения | accelerationpercentage |
| ЗаписьВидеоПутьКДвижкуTTS | audioenginetts |
| ЗаписьВидеоПутьКСлайдуЗаголовок | featuretitleslidepath |
| ЗаписьВидеоПутьКСлайдуФинал | finalslidepath |
| ЗаписьВидеоСкоростьПроизношения | speedofspeech |
| ЗаписьВидеоСкоростьПроизношенияТекстаБезОзвучки | speedofspeechwithouttts |
| ЗаписьВидеоСкрытьСлужебныеОкна | hideservicewindows |
| ЗаписьВидеоСловарьЗамен | changewordslib |
| ЗаписьВидеоТипОзвучкиTTS | ttstype |
| ЗаписьВидеоФайлВодянойЗнак | watermarkfile |
| ЗаписьВидеоФайлКурсораМышки | mousecurfile |
| ЗаписьВидеоФормироватьИнструкциюТипHTML | instructiontypehtml |
| ЗаписьВидеоФормироватьИнструкциюТипMarkdown | instructiontypemarkdown |
| ЗаписьВидеоЭмулироватьДвиженияМышкиSikuliX | emulatemousemovement |
| ЗаписьВидеоПутьКОбработкеДвижкаTTS | pathprocessingenginetts |
| ЗаписьВидеоФормироватьИнструкциюТипВидео | instructiontypevideo |
| ЗаписьВидеоИнструмент | videocapturetool |
| ЗаписьВидеоЭкранВысота | screenheight |
| ЗаписьВидеоЭкранШирина | screenwidth |
| ЗаписьВидеоЭкранСлева | screenleft |
| ЗаписьВидеоЭкранСверху | screentop |
| ЗаписьВидеоЭмулироватьВводСКлавиатуры | emulatekeyboardinput |
| ЗапускатьКлиентТестированияСМаксимизированнымОкном | runtestclientwithmaximizedwindow |
| ЗапускатьТестКлиентВРежимеОтладки | testclientdebug |
| ИмяКаталогаЛогОшибок | texterrorslogname |
| Имя | Name |
| ИмяКомпьютера | ComputerName |
| ИмяСборки | buildname |
| ИмяТекущейСборки | NameCurrentBuild |
| ИмяФайлаPIDTestManager | filenamepidtestmanager |
| ИмяФайлаВнешнихКомандФреймворка | fileofcommand |
| ИмяФайлаЛогВыполненияСценариев | textlogname |
| РазмерБуфераЛогаВыполненияСценариев | textlogbuffersize |
| ИнтервалВыполненияШагаЗаданныйПользователем | SpacingStepSpecifiedUser |
| ИскатьЭлементыФормыПоИмени | searchformelementsbyname |
| ИспользоватьSikuliXСервер | usesikulixserver |
| КаталогВыгрузкиAllure | allurepath |
| КаталогВыгрузкиAllureБазовый | allurepathbase |
| КаталогВыгрузкиCucumberJson | cucumberreportpath |
| КаталогВыгрузкиСППР | modelingreportpath |
| ИмяКонфигурацииСППР | ModelingConfigurationName |
| ВерсияКонфигурацииСППР | ModelingConfigurationVersion |
| КаталогВыгрузкиJUnit | junitpath |
| КаталогВыгрузкиИнструкцийВидео | videopath |
| КаталогВыгрузкиСкриншотов | outputscreenshot |
| КаталогиБиблиотек | librarycatalogs |
| КаталогИнструментов | instrpath |
| КаталогВременныхФайлов | TemporaryFilesDirectory |
| КаталогиСкриптовSikuliX | sikulixscriptpath |
| КаталогДляГенерацииКартинок | pathforpicturegeneration |
| КаталогИсполняемогоФайла | pathtoplatform |
| КаталогОтносительноКоторогоНадоСтроитьИерархию | directorytobuildhierarchy |
| КаталогПроекта | projectpath |
| КаталогФич | featurepath |
| КлиентТестирования | TestClient |
| КлиентыТестирования | testclienttable |
| КлючиОтладки | testclientdebugkeys |
| КоличествоПопытокВыполненияДействия | numberofattemptstoperformanaction |
| КоличествоПопытокВыполненияСценария | NumberOfAttemptsToExecuteTheScript |
| КоличествоСекундПоискаОкна | timetofindwindow |
| КомандаОткрытияФичиВТекстовомРедакторе | commandtoopenfeatureintexteditor |
| КомандаСделатьСкриншот | commandscreenshot |
| ИспользоватьКомпонентуVanessaExt | useaddin |
| ЗавершатьРаботуЕслиНеПолучилосьВыполнитьТихуюУстановкуКомпоненты | QuitIfSilentInstallationAddinFails |
| ИспользоватьВнешнююКомпонентуДляСкриншотов | useaddinforscreencapture |
| СпособСнятияСкриншотовВнешнейКомпонентой | screencaptureaddinmethod |
| ПроцессыДляСнятияСкриншотов | ProcessesForTakingScreenshots |
| НомерСтрокиДляЗапускаСТекущегоШагаСценария | stepnumber |
| ОбновлятьДеревоПриНачалеВыполненияСценария | updatetreewhenscenariostarts |
| ОбновлятьСтатистикуВДереве | updatestatistics |
| ОстановкаПриВозникновенииОшибки | stoponerror |
| ОтчетAllure | AllureReport |
| ОтчетJUnit | JUnitReport |
| ОтчетCucumber | CucumberReport |
| ОтчетСППР | ModelingReport |
| ПаузаПриОткрытииОкна | pauseonwindowopening |
| НомерПервогоСценарияДляЗапуска | NumberFirstScriptForLaunch |
| ПоказыватьНомерСтрокиДереваПриВозникновенииОшибки | showrownumberonerror |
| ПортЗапускаТестКлиента | PortTestClient |
| ПриравниватьPendingКFailed | pendingequalfailed |
| РазличатьBrokenИFailedПоКлючевомуСловуТогда | distinguishbrokenorfailedbythenkeyword |
| ВыполнятьSleepЧерезPing | dosleepusingping |
| ЗапрещатьПерезаписыватьПеременные | banoverwritingvariables |
| ОбновлятьТаблицыФормыПриПолученииЗначения | updateformtableswhengettingvalue |
| СчитатьОбычныйИНеразрывныйПробелыОдинаковыми | treatnbspandspaceasequal |
| ПолучатьМакетыСПомощьюРасширенияVAExtension | getlayoutsusingextensionvaextension |
| ЗаменятьТабыНаПробелы | replacetabswithspaces |
| ПутьКИнфобазе | PathToInfobase |
| ПутьКФайлуДляВыгрузкиСтатусаВыполненияСценариев | logpath |
| СниматьСкриншотКаждогоОкна1С | onerrorscreenshoteverywindow |
| СниматьСкриншотыБраузера | TakeBrowserScreenshots |
| Синоним | Synonym |
| СобиратьДанныеОСостоянииАктивнойФормыПриОшибке | getactiveformdataonerror |
| СобиратьДанныеОСостоянииВсехФормПриОшибке | getallformsdataonerror |
| СобиратьДанныеОСетевыхСоединениях | collectnetworkconnectiondata |
| СобиратьДанныеОПроцессахОС | collectdataoftheoperatingsystemprocesses |
| СобиратьДанныеОЗначенияхПеременных | CollectDataOnVariableValues |
| СобиратьДанныеПоПокрытиюКода | CollectCodeCoverageData |
| РежимЗамераПокрытия | CodeCoverageMeasurementMode |
| КаталогВыгрузкиЗамеров | MeasurementsOutputDirectory |
| ФорматРезультатаЗамеров | MeasurementResultFormat |
| ПутьККонфигуратору | DesignerPath |
| СтрокаСоединенияСБазой | InfobaseConnectionString |
| ЛогинАдминистраторСборДанныхПоПокрытию | CodeCoverageAdminLogin |
| ПарольАдминистраторСборДанныхПоПокрытию | CodeCoverageAdminPassword |
| ОстанавливатьПрогонПриОшибкеЗамера | StopRunOnMeasurementError |
| КомандаЗапускаБраузера | browserlaunchcommand |
| ИспользоватьБраузерПлюсWebSocket | usebrowserwebsocket |
| ЭмулироватьДвиженияМышкиVanessaExt | emulatemousemovementswithVanessaExt |
| ЭмулироватьВводКлавиатурыVanessaExt | emulatekeyboardinputwithVanessaExt |
| СмещениеПоГоризонталиДвиженияМышкиVanessaExt | hrizontaloffset |
| СмещениеПоВертикалиДвиженияМышкиVanessaExt | verticaloffset |
| КоличествоШаговПриДвиженииМышкиVanessaExt | thenumberofstepswhenmovingthemouse |
| ПаузаМеждуШагамиПриДвиженииМышкиVanessaExt | timeoutbetweenstepswhenmovingthemouse |
| ПодсвечиватьКликМышкиВБраузереVanessaExt | hlightmouseclicksinbrowser |
| ЦветПодсветкиКликаМышкиVanessaExt | mouseclickhighlightcolor |
| РадиусПодсветкиКликаМышкиVanessaExt | mouseclickhighlightradius |
| ДлительностьПодсветкиКликаМышкиVanessaExt | mouseclickhighlightduration |
| ТолщинаПодсветкиКликаМышкиVanessaExt | mouseclickhighlightwidth |
| ПрозрачностьПодсветкиКликаМышкиVanessaExt | mouseclickhighlighttransparency |
| ПоискКартинокСПомощьюКомпонентыVanessaExt | findingpicturesusingaddinvanessaext |
| ПорогПоискаКартинки | PictureSearchThreshold |
| ИгнорироватьОшибкиПоискаЭлементовВБраузере | ignorebrowsersearcherrors |
| ИспользоватьUIAutomation | UseUIAutomation |
| КоэффициентМасштабированияЭкрана | scalefactor |
| ИнструкцияHTML | HTMLInstruction |
| ИнструкцияMarkdown | MarkdownInstruction |
| СоздаватьИнструкциюHTML | htmlcreate |
| СоздаватьИнструкциюMarkdown | markdowncreate |
| КаталогВыгрузкиИнструкцийHTML | htmlpath |
| КаталогВыгрузкиИнструкцийMarkdown | markdownpath |
| ВключитьОзвучкуHTML | EnableHTMLVoiceover |
| ТемпОзвучкиHTML | HTMLVoiceOverTempo |
| ДиапазонОзвучкиHTML | HTMLVoiceoverRange |
| ГолосОзвучкиHTML | HTMLVoiceoverVoice |
| АвтонумерацияШагов | autonumberingofsteps |
| ТекстовыеИнструкцииГруппаШаговКакШаг | TextStepGroupAsStep |
| ДобавлятьИмяФичиВТекстовуюИнструкцию | AddFeatureNameToTextInstruction |
| ДобавлятьИмяСценарияВТекстовуюИнструкцию | AddScenarioNameToTextInstruction |
| СтилиHTMLИнструкции | htmlstyles |
| ВариантСтилейHTMLИнструкции | VariantsHTMLInstructions |
| СоздаватьИнструкциюВидео | videocreate |
| ОзвучиватьВыполнениеСценария | soundscenarioexecution |
| СоздаватьПодкаталогВКаталогеAllureДляЭтойСборки | createsubfolderforbuild |
| СписокИсключаемыхПеременныхAllure | allureexcludevars |
| СписокТеговИсключение | ignoretags |
| СписокТеговОтбор | filtertags |
| ТаймаутДляАсинхронныхШагов | timeoutforasynchronoussteps |
| МаксимальноеВремяВыполненияДействия | MaximumExecutionTimeAction |
| СписокСценариевДляВыполнения | scenariofilter |
| СписокФичДляВыполнения | FeaturesToRun |
| ТаймаутЗапуска1С | testclienttimeout |
| ТегTreeВключенПоУмолчанию | thetreetagisenabledbydefault |
| ТипКлиента | ClientType |
| УровеньОтчета1 | reportlevel1 |
| УровеньОтчета2 | reportlevel2 |
| УровеньОтчета3 | reportlevel3 |
| ГруппировкаTestSuites | testsuites |
| ПрикладыватьКОтчетуAllureЖурналРегистрацииВыполненияСценария | attacheventlogtotheallurereport |
| ПрикладыватьКОтчетуAllureДанныеОСостоянииАктивнойФормы | attachactiveformdatatotheallurereport |
| ПрикладыватьКОтчетуAllureДанныеОЗначенияхПеременных | attachvariablestotheallurereport |
| ПрикладыватьФайлыMxlКОтчетуAllure | attachmxlfilestoallurereport |
| ПрикладыватьФайлыXlsxКОтчетуAllure | attachxlsxfilestoallurereport |
| ПрикладыватьФайлыMxlСохраненныеВФорматеHTMLКОтчетуAllure | attachmxlfilessavedinhtmlformattoallurereport |
| ПрикладыватьДополнительныеДанныеПриСравненииЗначенияСЭталономAllure | attachadditionaldatawhencomparingvaluewithreferenceallure |
| ПодставлятьВОтчетеAllureЗначенияПеременных | setvariablevaluesinstepsallurereport |
| ПрикладыватьКОтчетуAllureДанныеОСостоянииВсехФорм | attachallformsdatatotheallurereport |
| ПрикладыватьКОтчетуAllureДанныеОСетевыхСоединениях | attachnetworkconnectiondatatotheallurereport |
| ПрикладыватьКОтчетуAllureДанныеОПроцессахОС | attachdataoftheoperatingsystemprocessestotheallurereport |
| ТегиПропускающиеСценарийAllure | tagsskippingscript |
| ЯзыкГенератораGherkin | gherkinlanguage |
| ПоставщикПользовательскихНастроек | usersettingsprovider |
| АдресПользовательскихНастроек | addressofcustomsettings |
| ИспользоватьРедакторVanessaEditor | usevanessaeditor |
| ТемаРедактораVanessaEditor | vanessaeditortheme |
| СимволКомментарияСценария | scriptcommentmarker |
| ПоказыватьМиниатюруКода | showcodeminiature |
| ПроверкаСинтаксисаВРедакторе | syntaxcheckingineditor |
| ОтображениеТабуляцииИПробелов | displayingtabsandspaces |
| ПриНажатииЭскейпВРедактореЗакрытьФорму | OnClickingEscapeInTheEditorCloseTheForm |
| ИспользоватьДанныеТекущейФормыПриПодбореШагов | usecurrentformdatawhenselectingsteps |
| ПоказыватьСтрокиПодсценариевVanessaEditor | showsubscenariolines |
| ПоказыватьЗначенияПеременныхВСтрокахРедактора | ShowVariableValuesInEditorLines |
| ОткрыватьНачальнуюСтраницуПриЗапуске | OpenStartPageAtStartup |
| СкриншотыjUnit | junitscreenshots |
| ЗаписыватьСценарииВJunitЧерезTestSuite | WriteScriptsInjUnitViaTestSuite |
| МетаданныеБиблиотек | stepsfrommetadata |
| КаталогКешОзвучкиДляИнтерактивнойСправки | VoiceActingCacheDirectoryForOnlineHelp |
| СоздаватьФайлыОзвучкиДляСправки | CreateVoiceoversForOnlineHelp |
| ПодключатьГорячуюКлавишуДляПолученияСправкиОбЭлементе | ConnectAHotkeyToGetHelpAboutCurrentItem |
| ЗакрыватьСценарийИнтерактивнойСправкиПослеВыполнения | CloseInteractiveHelpScriptAfterExecution |
| ПоказыватьПомощникПриПервомЗапуске | ShowHelperOnFirstLaunch |
| ОтключатьДляПолейВозможностьЗатиранияТекстаПриСерверномВызове | DisableForFieldsAbilityToOverwriteTextWhenServerCall |
| ОбучениеЗапуститьУрок | LearningRunLesson |
| ОбучениеВидео | LearningVideo |
| ОбучениеPDF | LearningPDF |
| ОбучениеMD | LearningMD |
| ЗапускатьСерверMCPПриЗапускеVA | StartMCPServerOnVAStartup |
| ПортСервераMCP | MCPServerPort |
| AIЗаписыватьСлужебныеДанныеВЖР | WriteMCPServiceDataToEventLog |
| НастройкиMCPИнструментов | MCPTools |
| MCPПроверятьПробелПередЗвездочкойВЗаголовкеОкна | MCPCheckSpaceBeforeStarInWindowTitle |
| MCPПроверятьПустыеГруппыШагов | MCPCheckEmptyStepGroups |
| MCPПроверятьШагКакГруппуШагов | MCPCheckStepUsedAsGroup |
| MCPПроверятьИмяГруппыБезЗвездочки | MCPCheckGroupNameWithoutStar |
| MCPПроверятьПоследовательностьПанелей | MCPCheckPanelSequence |
| ИспользоватьШаблонНовойФичи | UseTemplateForNewFeature |
| ПутьКШаблонуНовойФичи | DirectoryOfNewFeatureTemplate |
| ДымовыеТестыЯзыкШагов | SmokeTestsLanguageSteps |
| ДымовыеТестыКаталогВыходныхФайлов | SmokeTestsDirectoryOutputFiles |
| ДымовыеТестыОчищатьКаталогВыходныхФайлов | SmokeTestsCleanDirectoryOutputFiles |
| ДымовыеТестыКаталогФайловИсключений | SmokeTestsDirectoryFileExceptions |
| ДымовыеТестыТолькоВведенныеОбъекты | SmokeTestsOnlyEnteredObjects |
| ДымовыеТестыТолькоИзмененныеОтносительноКонфигурацииПоставщика | SmokeTestsOnlyChangedRelativeToVendorConfiguration |
| ДымовыеТестыИмяКонфигурацииПоставщика | SmokeTestsVendorConfigurationName |
| ДымовыеТестыПутьКФайлуНастроекСценариев | SmokeTestsPathToFileSettingsScripts |
| ДымовыеТестыНачальнаяДатаДляПодбораДокументов | SmokeTestsStartingDateForSelectionDocuments |
| ДымовыеТестыСортироватьДокументыПоДатеУбыв | SmokeTestsSortDocumentsByDescendingDate |
| ДымовыеТестыПользовательИнформационнойБазы | SmokeTestsInfobaseUser |
| КаталогOutputAllure | allurepath |
| КаталогOutputAllureБазовый | allurepathbase |
| КаталогOutputCucumberJson | cucumberreportpath |
| КаталогOutputjUnit | junitpath |
| КаталогOutputИнструкцияHTML | htmlpath |
| КаталогOutputИнструкцияMarkdown | markdownpath |
| КаталогOutputИнструкцияВидео | videopath |
| КаталогOutputСкриншоты | outputscreenshot |
| Этот клиент | This client |
| Тонкий | Thin |
| Толстый | Thick |
| ЗамерДляКаждогоСценария | MeasurementForEachScenario |
| ЗамерДляВсегоПрогона | MeasurementForWholeRun |
| Стандартный | Standard |
| SonarQube | SonarQube |

## 9. Как обновлять документ

Список параметров живёт в двух функциях (см. §1). При обновлении обработки достаточно перечитать их и перегенерировать таблицу §8:

- `Forms/УправляемаяФорма/Module.bsl` → `ИменаКлючейОбщихНастроек()` (строки вида `ТаблицаИменНоваяСтрока("ИмяRU", "AliasEN", ...)`);
- `Forms/ОбщегоНазначенияVA/Module.bsl` → `КоллекцияКомандЗапуска()` (строки вида `КоллекцияКоманд.Вставить("ИмяRU", Новый Структура("Р, А", "ИмяRU", "AliasEN"))`).

Значения по умолчанию и полный состав настроек — `ObjectModule.bsl` → `СтруктураОбщихНастроек()`.

## 10. Проверенный пакетный прогон (факт)

Конфигурация ниже проверена фактическим прогоном из командной строки: клиент поднимается, сценарии исполняются, JUnit пишется.

### 10.1. Скрипт

`C:\luponos\edt\utEnis\VA\start.ps1` — один вызов закрывает весь цикл:

1. (опционально) деплой расширения в базу: `/LoadConfigFromFiles` с `-Extension` → отдельный `/UpdateDBCfg -Extension` → контроль `/DumpDBCfg ... -Extension`;
2. генерация `VAParams.json` из эталонного шаблона;
3. запуск менеджера: `1cv8c /TESTMANAGER /S<сервер> /N<пользователь> /P<пароль> /Execute <epf> /C"VAParams=<json>"`;
4. ожидание окончания прогона (логи не меняются N секунд);
5. принудительное закрытие менеджера и тест-клиента (`taskkill /T /F`).

Ключевые ключи скрипта: `-SkipDeploy`, `-PreStartTestClient` (поднять `/TESTCLIENT` до менеджера и подождать), `-TestClientPort`, `-VaTimeoutSec`, `-SettleSec`.

### 10.2. Рабочий `VAParams`

Обязательный минимум, проверенный на практике:

| Ключ | Значение |
|---|---|
| `StartFeaturePlayer` | `1` |
| `КаталогФич` | путь к каталогу `.feature` |
| `ЗагрузкаФичПриОткрытии` | `1` (`Загружать`) |
| `КлиентТестирования.ДиапазонПортовTestclient` | свободный порт, например `48001` |
| `КлиентТестирования.ОпределятьРеальныйПортНаКоторомЗапустилсяКлиентТестирования` | `Истина` |
| `ОтчетJUnit.КаталогВыгрузкиJUnit` | каталог отчёта |
| `КаталогФайловВыводаСлужебныхСообщений` | рабочий каталог без кириллицы в пути |

Настройки — **вложенная** структура (`КлиентТестирования.*`, `ОтчетJUnit.*`); плоские ключи верхнего уровня обработка не применяет.

Строка соединения тест-клиента передаётся без кавычек: `Srvr=<host:port>;Ref=<база>;`, доп. параметры — `/N<пользователь> /P<пароль>`.

Порядок экранирования `/C`: сначала `;` → `\;`, затем `"` → `""`.

### 10.3. Почему клиент не подключается (типовая ошибка)

`Клиент тестирования не подключен` (`Forms/КлиентТестирования/Module.bsl:1090`) означает, что в контексте нет `ТестовоеПриложение`. Имя клиента берётся только из таблицы клиентов (`Forms/УправляемаяФорма/Module.bsl:26082`, `28380`), а `ТекущиеДанныеКлиентаТестирования()` ищет строку с `ЭтотКлиент = Истина`. Пустая таблица клиентов = пустое имя = подключение не выполняется.

### 10.4. Фактический результат

Прогон 2026-12-11 (сервер `192.168.1.3:1640\dev_itc5`, платформа 8.3.27.1719, VA 1.2.043.54):

- `build\reports\smoke-junit.xml`: `tests=24, failures=1`;
- единственное падение — `TC-26. Округление вверх до точности вида цены` (ожидалось `100,5`, получено `100`) — прикладной дефект расширения, не механизма прогона;
- 3 сценария пропущены по предусловиям (`_НастройкиПереоценки` без активных записей, нет сигналов переоценки).

Артефакты прогона: `build\run.log`, `build\va-args.txt` (фактическая строка запуска), `build\va-out.txt`, `build\reports\smoke-junit.xml`.

### 10.5. Как доказать, что в базе именно текущая сборка

Непустой `deploy-check.cfe` доказывает только факт применения, но не соответствие исходникам. Содержательная проверка — выгрузить **применённую** версию и сравнить модули:

```
DESIGNER /N"<польз>" /P"<пароль>" /IBConnectionString Srvr="<host:port>";Ref="<база>"; ^
  /DumpConfigToFiles"<каталог>" -Extension <ИмяРасширения> /Out"<лог>"
```

Затем каждый `.bsl` выгрузки сравнивается с соответствующим модулем `src` проекта (нормализация: убрать BOM, `CRLF` → `LF`, обрезать хвостовые пробелы). Соответствие путей: `CommonModules\<Имя>\Ext\Module.bsl` → `src\CommonModules\<Имя>\Module.bsl`, `Ext\ManagedApplicationModule.bsl` → `src\Configuration\ManagedApplicationModule.bsl`, `Ext\SessionModule.bsl` → `src\Configuration\SessionModule.bsl`.

Проверка 2026-12-11 для `УТ_ЕС_11_4_ПереоценкаТоваров`: в выгрузке 4 модуля `.bsl`, в `src` — те же 4; совпало 4, различий 0, файлов без пары 0. То есть прогон с `-SkipDeploy` выполнялся на сборке, идентичной текущим исходникам.
