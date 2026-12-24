import Foundation

/// Gives song titles their Turkish letters back.
///
/// Apple's catalogue has lost some of them, mostly ı, ğ and İ: "Sari Odalar",
/// "Kaybolan Yillar". These are the affected titles of the artists in
/// `GenreCatalogue`. Whole titles are compared instead of words, so "Once" or
/// "Kor" stay what they are.
enum TurkishSpelling {
    static func restored(_ title: String) -> String {
        if let correct = correctSpelling(of: title) { return correct }

        // In "Sari Gelin (feat. Nev)" only the name is replaced.
        let ends = [" (", " [", " - "].compactMap { title.range(of: $0)?.lowerBound }
        guard let end = ends.min(),
              let correct = correctSpelling(of: String(title[..<end])) else { return title }
        return correct + title[end...]
    }

    private static func correctSpelling(of title: String) -> String? {
        guard let correct = titles[SongFilter.words(title)] else { return nil }
        // Capitals are the artist's own choice: "RÜYA" by manifest.
        let isSame = correct.compare(title, options: .caseInsensitive, locale: Locale(identifier: "tr")) == .orderedSame
        return isSame ? title : correct
    }

    /// The correct titles by their plain letters.
    private static let titles: [String: String] = Dictionary(
        [
            "Abdülcanbaz", "Acıta Acıta", "Acıyı Sevmek Olur mu", "Ağıt", "Ah İstanbul",
            "Akıyor Zaman", "Aldım Başımı Gidiyorum", "Aldırma Deli Gönlüm", "Araf (Saygı1)",
            "Aşkına Da Sana Da", "Ateşi Yak", "Aynı Rayda", "Ayrılık", "Baba Film Müziği",
            "Bahçada Yeşil Çınar", "Bana Bi'şey Olmaz", "Başka Bir Alem", "Belalım",
            "Ben Hayatın Mağlubuyum", "Beni Yalnız Koma", "Bi' Seni Konuşurum",
            "Bir Ay Doğar İlk Akşamdan Geceden", "Cambaz (Saygı1)", "Can Bedenden Çıkmayınca",
            "Canımsın Sen", "Çete İşi", "Çok Geç", "Çöl Aslanları", "Dargın Mahkum", "Darılmak Yok",
            "Dayı", "Deli Oğlan", "Deli Ya (Farkın Ortada)", "Direniş Destanı", "Doğmadan Önce",
            "Düşmez Kalkmaz", "Efkarlı Yaprak", "En İyi Kızlar", "Faydası Yok", "Fırat Ağıtı",
            "Fotoğraf", "Geçmişin Yükü", "Gel Otur Yanıma", "Gelemiyorum Yanına", "Gerekli Şeyler",
            "Gitme Sana Muhtacım", "Göçmenler", "Göğe Bakmak İçin", "Göğüs Kafesimde 1 Dakika",
            "Gönlüm Göçebe", "Gözbebeğim Sen Çok Yaşa", "Hayır Olamaz",
            "Hem Okudum Hem Yazdım - Çağrı", "İçim Sızlıyor", "İçimdeki Fırtına", "İçine",
            "İhanetten Geri Kalan", "İki Gözüm", "İkili Delilik", "İlk Aşkım", "İmdat", "İnan Et",
            "İncelikler", "İstanbul Efendisi", "İstanbul'un Kızları", "İsyanlar", "İtaat Etme",
            "İtiraf", "Kaç Yıl Geçti Aradan", "Kaçın Kurası", "Kalbimdeki Sancı", "Kardak Zeybeği",
            "Karışmasın Kimseler", "Karşı Yaka", "Karşıyım", "Kaybolan Yıllar", "Keskin Bıçak",
            "Kırmızı Çiçeklinin Öyküsü", "Kilitli Kapılar Açılsa", "Kimseler İstemiyor",
            "Küçük Kurbağa", "Küçük Sevgilim (Saygı1)", "Letter to Mimaroğlu", "Mağusa Limanı",
            "Masum Değiliz", "Mühim Değil", "Mütemadiyen Ağlıyorum", "Nasıl desin Def", "Ölüyorum",
            "Özgür Ruh", "Rüya", "Sarı Çizmeli Mehmet Ağa", "Sarı Gelin", "Sarı Odalar", "Saydım",
            "Selvi Boylum Al Yazmalım", "Sen Ağlama", "Sen De İnanma", "Sen Eşittir Ben",
            "Senden İnsaf Diler Yarın", "Seni Kimler Aldı", "Senin İçin Geldim", "Sıkı Tutun",
            "Sil Baştan", "Son Bakış", "Sonra Görüşelim", "Söyle Canım", "Şanıma İnanma",
            "Şehnaz Zeybek", "Şeytan Bunun Neresinde", "Şikayetim Var", "Taşa Basma İz Olur",
            "Tavus Havası", "Tutki Çıldırdım", "Tükeneceğiz", "Uçurum", "Ufaklık", "Unutamadım",
            "Vanilyalı Dondurma", "Ve Gülümse Şimdi", "Vur Yüreğim", "Yalnız Kalsın",
            "Yalnızca Sitem", "Yanarım", "Yanımda Kal", "Yanıyorum", "Yansın İstanbul",
            "Yar Olmadın", "Yaslanan Gençlik", "Yatağım Boş", "Yazımı Kışa Çevirdin",
            "Yitik İnsan", "Yolun Başı", "Yüzde Seksen", "Zor Sevdiğimden"
        ].map { (SongFilter.words($0), $0) },
        uniquingKeysWith: { first, _ in first }
    )
}
