/**
 * Localized copy for transactional emails (Resend), keyed the same way
 * as lib/i18n.js's profiles.language values (en/es/uk/pt/de/fr/ja,
 * falling back to en for anything else/unset). Kept separate from
 * lib/i18n.js since that file is browser-only (relies on
 * `document`/`localStorage`) and this is needed from Vercel serverless
 * functions instead - same reasoning as api/_push-copy.js.
 */
const WELCOME_EMAIL_COPY = {
  en: {
    subject: 'Welcome to Packmates AI 🧳',
    headerTitle: (name) => `Welcome to Packmates AI, ${name}!`,
    intro: "Your account is confirmed and ready to go. Packmates AI builds smart, weather-aware packing lists for every trip — so you never over-pack, under-pack, or forget the one thing you actually needed.",
    subIntro: "Here's what you can do right away:",
    bullet1: "Create a trip and get a packing list tailored to your destination's real forecast",
    bullet2: 'Invite packmates to share the same list and split what to bring',
    bullet3: 'Track your packing streak and level up as you travel more',
    cta: 'Start your first trip',
    footerHelp: (email) => `Need help? Reach us any time at <a href="mailto:${email}" style="color:#0c7a7a;">${email}</a>.`,
    unsubscribe: 'Unsubscribe from this newsletter',
  },
  es: {
    subject: 'Bienvenido(a) a Packmates AI 🧳',
    headerTitle: (name) => `¡Bienvenido(a) a Packmates AI, ${name}!`,
    intro: 'Tu cuenta está confirmada y lista. Packmates AI crea listas de empaque inteligentes y según el clima para cada viaje — para que nunca empaques de más, de menos, ni olvides lo que realmente necesitabas.',
    subIntro: 'Esto es lo que puedes hacer de inmediato:',
    bullet1: 'Crea un viaje y obtén una lista de empaque adaptada al pronóstico real de tu destino',
    bullet2: 'Invita a tus packmates a compartir la misma lista y repartir qué llevar',
    bullet3: 'Sigue tu racha de empaque y sube de nivel mientras más viajas',
    cta: 'Comienza tu primer viaje',
    footerHelp: (email) => `¿Necesitas ayuda? Escríbenos cuando quieras a <a href="mailto:${email}" style="color:#0c7a7a;">${email}</a>.`,
    unsubscribe: 'Cancelar la suscripción a este boletín',
  },
  uk: {
    subject: 'Ласкаво просимо до Packmates AI 🧳',
    headerTitle: (name) => `Ласкаво просимо до Packmates AI, ${name}!`,
    intro: 'Ваш обліковий запис підтверджено й готовий до роботи. Packmates AI створює розумні, враховуючі погоду списки речей для кожної подорожі — тож ви ніколи не спакуєте забагато, замало чи не забудете те, що справді було потрібно.',
    subIntro: 'Ось що ви можете зробити прямо зараз:',
    bullet1: 'Створіть подорож і отримайте список речей, адаптований до реального прогнозу для вашого напрямку',
    bullet2: 'Запросіть супутників, щоб ділитися одним списком і розподіляти, що брати',
    bullet3: 'Стежте за своєю серією пакування та підвищуйте рівень, подорожуючи більше',
    cta: 'Почати свою першу подорож',
    footerHelp: (email) => `Потрібна допомога? Пишіть нам у будь-який час на <a href="mailto:${email}" style="color:#0c7a7a;">${email}</a>.`,
    unsubscribe: 'Відписатися від цієї розсилки',
  },
  pt: {
    subject: 'Bem-vindo(a) ao Packmates AI 🧳',
    headerTitle: (name) => `Bem-vindo(a) ao Packmates AI, ${name}!`,
    intro: 'Sua conta está confirmada e pronta para uso. O Packmates AI cria listas de viagem inteligentes e adaptadas ao clima para cada viagem — para você nunca levar demais, de menos, ou esquecer aquilo que realmente precisava.',
    subIntro: 'Veja o que você já pode fazer:',
    bullet1: 'Crie uma viagem e receba uma lista adaptada à previsão real do seu destino',
    bullet2: 'Convide packmates para compartilhar a mesma lista e dividir o que levar',
    bullet3: 'Acompanhe sua sequência de malas e suba de nível conforme viaja mais',
    cta: 'Comece sua primeira viagem',
    footerHelp: (email) => `Precisa de ajuda? Fale com a gente quando quiser em <a href="mailto:${email}" style="color:#0c7a7a;">${email}</a>.`,
    unsubscribe: 'Cancelar inscrição nesta newsletter',
  },
  de: {
    subject: 'Willkommen bei Packmates AI 🧳',
    headerTitle: (name) => `Willkommen bei Packmates AI, ${name}!`,
    intro: 'Dein Konto ist bestätigt und einsatzbereit. Packmates AI erstellt smarte, wetterbewusste Packlisten für jede Reise — damit du nie zu viel, zu wenig oder genau die eine Sache vergisst, die du gebraucht hättest.',
    subIntro: 'Das kannst du sofort tun:',
    bullet1: 'Erstelle eine Reise und erhalte eine Packliste, zugeschnitten auf die echte Vorhersage deines Reiseziels',
    bullet2: 'Lade Packmates ein, dieselbe Liste zu nutzen und aufzuteilen, was mitgebracht wird',
    bullet3: 'Verfolge deine Pack-Serie und steige im Level auf, je mehr du reist',
    cta: 'Starte deine erste Reise',
    footerHelp: (email) => `Brauchst du Hilfe? Schreib uns jederzeit an <a href="mailto:${email}" style="color:#0c7a7a;">${email}</a>.`,
    unsubscribe: 'Newsletter abbestellen',
  },
  fr: {
    subject: 'Bienvenue sur Packmates AI 🧳',
    headerTitle: (name) => `Bienvenue sur Packmates AI, ${name} !`,
    intro: 'Votre compte est confirmé et prêt à l\'emploi. Packmates AI crée des listes de bagages intelligentes et adaptées à la météo pour chaque voyage — pour que vous n\'emportiez jamais trop, pas assez, ou n\'oubliiez la seule chose dont vous aviez vraiment besoin.',
    subIntro: 'Voici ce que vous pouvez faire dès maintenant :',
    bullet1: 'Créez un voyage et obtenez une liste de bagages adaptée aux prévisions réelles de votre destination',
    bullet2: 'Invitez des Packmates à partager la même liste et à répartir ce qu\'il faut emporter',
    bullet3: 'Suivez votre série de préparation et montez de niveau en voyageant davantage',
    cta: 'Commencez votre premier voyage',
    footerHelp: (email) => `Besoin d'aide ? Contactez-nous à tout moment à <a href="mailto:${email}" style="color:#0c7a7a;">${email}</a>.`,
    unsubscribe: 'Se désabonner de cette newsletter',
  },
  ja: {
    subject: 'Packmates AIへようこそ 🧳',
    headerTitle: (name) => `Packmates AIへようこそ、${name}さん！`,
    intro: 'アカウントの確認が完了し、ご利用いただけます。Packmates AIは、すべての旅行に合わせて天気に基づいたスマートなパッキングリストを作成します — 荷物の詰めすぎ、不足、本当に必要だったものを忘れる心配はもうありません。',
    subIntro: 'さっそくできることはこちらです：',
    bullet1: '旅行を作成して、旅行先の実際の天気予報に合わせたパッキングリストを手に入れましょう',
    bullet2: 'Packmatesを招待して同じリストを共有し、持ち物を分担しましょう',
    bullet3: '荷造りの連続記録を記録し、旅行を重ねてレベルアップしましょう',
    cta: '最初の旅行を始める',
    footerHelp: (email) => `お困りのことがあれば、いつでも<a href="mailto:${email}" style="color:#0c7a7a;">${email}</a>までご連絡ください。`,
    unsubscribe: 'このニュースレターの配信を停止する',
  },
};

function welcomeEmailCopy(lang) {
  return WELCOME_EMAIL_COPY[lang] || WELCOME_EMAIL_COPY.en;
}

module.exports = { welcomeEmailCopy };
