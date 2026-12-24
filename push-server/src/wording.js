/** What the friend reads. `category` names the buttons the app registered for it. */
export function wording(event, name, lang) {
  const en = lang === 'en';
  switch (event.kind) {
    case 'water':
      return {
        category: 'FRIEND_WATER',
        title: en ? `💧 ${name} is thinking of you` : `💧 ${name} seni düşünüyor`,
        body: en ? 'Time for a glass of water!' : 'Bir bardak su içme zamanı!',
      };
    case 'song':
      return {
        category: 'FRIEND_SONG',
        title: en ? `🎵 ${name} sent you a song` : `🎵 ${name} sana bir şarkı gönderdi`,
        body: event.artist ? `${event.title} · ${event.artist}` : event.title,
      };
    case 'request':
      return {
        category: 'FRIEND_REQUEST',
        title: en ? '👋 New follow request' : '👋 Yeni takip isteği',
        body: en ? `${name} wants to follow each other.` : `${name} seninle takipleşmek istiyor.`,
      };
    default:
      return {
        category: 'FRIEND_ACCEPT',
        title: en ? '🎉 Request accepted' : '🎉 İsteğin kabul edildi',
        body: en ? `You and ${name} now follow each other.` : `${name} ile artık takipleşiyorsunuz.`,
      };
  }
}
