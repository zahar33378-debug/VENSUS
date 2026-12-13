# Сборка VENSUS для iPhone

## Что уже настроено
- Expo / React Native проект с iOS bundle identifier `com.vensus.app`.
- EAS Build profiles `preview` и `production`.
- Команды `npm run build:ios:preview` и `npm run build:ios`.

## Что требуется от владельца приложения
1. Аккаунт Expo: https://expo.dev/signup
2. Для установки на личные устройства через TestFlight или публикации в App Store — Apple Developer Program: https://developer.apple.com/programs/ (платная подписка).
3. Созданный Supabase project и публичные client credentials для реальной регистрации/чатов. Секретный `service_role` ключ нельзя помещать в приложение или отправлять в чат.

## Подготовка
В терминале в папке проекта:

```bash
npm install
npx eas-cli@latest login
npx eas-cli@latest init
```

Команда `eas init` создаст EAS project и выдаст Project ID. Вставьте его вместо `REPLACE_WITH_EAS_PROJECT_ID` в `app.json`.

Создайте `.env` на основе `.env.example` и укажите URL проекта Supabase и anon/public key:

```env
EXPO_PUBLIC_SUPABASE_URL=https://YOUR_PROJECT.supabase.co
EXPO_PUBLIC_SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

Затем выполните SQL из `supabase/schema.sql` в SQL Editor вашего Supabase проекта и разверните Edge Functions согласно основному README.

## Собрать iOS
Для внутреннего тестирования на зарегистрированных устройствах:

```bash
npm run build:ios:preview
```

Для TestFlight / App Store:

```bash
npm run build:ios
```

При первой сборке EAS предложит настроить Apple signing credentials. Войдите в Apple Developer через защищённый поток EAS. Не отправляйте пароли Apple ID, сертификаты или приватные ключи в чат.

После успешной сборки EAS покажет ссылку на `.ipa` / установку. Для TestFlight загрузите сборку через App Store Connect; публикация требует отдельного заполнения карточки приложения, privacy details, возрастного рейтинга и проверки Apple.

## Важные ограничения
- Этот архив — исходный проект, не готовый подписанный `.ipa`.
- В текущей среде нет доступа к вашему Expo/Apple аккаунтам и их signing credentials, поэтому подписанную сборку нельзя выпустить от вашего имени.
- До публичного запуска необходимо протестировать авторизацию, восстановление пароля, блокировки/жалобы, модерацию, privacy policy, удаление аккаунта и push notifications на реальных устройствах.
