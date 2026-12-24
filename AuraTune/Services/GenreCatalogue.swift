import Foundation

/// Artists that stand for each genre the app offers.
///
/// Spotify's text search answers "pop music" with songs called "Pop Muzik",
/// and its genre filter holds up for only some genres. Starting from names
/// that belong to a genre keeps every suggestion a real song of that genre.
enum GenreCatalogue {
    struct Entry {
        /// The Turkish scene or, where a genre hardly has one, the names closest to it.
        let turkish: [String]
        let international: [String]
        var hasTurkishScene = true
        /// Spotify's own genre filter, only where its results are dependable.
        /// It brings in new names the lists do not have.
        var spotifyGenre: String? = nil
    }

    /// Genres that are Turkish by nature: with mixed languages they stay Turkish.
    static func isTurkish(_ genre: String) -> Bool {
        ["Turkish Folk", "Turkish Classical", "Arabesque", "Anatolian Rock"].contains(genre)
    }

    /// Composers are listed among the artists, but other people play their works.
    static func isComposer(_ artist: String) -> Bool {
        [
            "Frédéric Chopin", "Claude Debussy", "Erik Satie", "Johann Sebastian Bach",
            "Ludwig van Beethoven", "Wolfgang Amadeus Mozart", "Antonio Vivaldi",
            "Pyotr Ilyich Tchaikovsky"
        ].contains(artist)
    }

    static func entry(for genre: String) -> Entry {
        switch genre {
        case "Pop": return pop
        case "Rock": return rock
        case "Lo-Fi": return loFi
        case "Jazz": return jazz
        case "Classical": return classical
        case "Hip-Hop": return hipHop
        case "Electronic": return electronic
        case "Indie": return indie
        case "R&B": return rnb
        case "Country": return country
        case "Metal": return metal
        case "K-Pop": return kPop
        case "Reggae": return reggae
        case "Blues": return blues
        case "Soul": return soul
        case "Funk": return funk
        case "Punk": return punk
        case "Folk": return folk
        case "Disco": return disco
        case "Techno": return techno
        case "House": return house
        case "Trance": return trance
        case "Dubstep": return dubstep
        case "Ambient": return ambient
        case "Acoustic": return acoustic
        case "Latin": return latin
        case "Afrobeat": return afrobeat
        case "Turkish Folk": return turkishFolk
        case "Turkish Classical": return turkishClassical
        case "Arabesque": return arabesque
        case "Anatolian Rock": return anatolianRock
        default: return pop
        }
    }

    // MARK: - Entries

    private static let pop = Entry(
        turkish: [
            "Tarkan", "Sezen Aksu", "Sertab Erener", "Hande Yener", "Murat Boz", "Hadise", "Edis",
            "Simge", "Mabel Matiz", "Kenan Doğulu", "Mustafa Sandal", "Gülşen", "Ajda Pekkan",
            "Yalın", "Buray", "Zeynep Bastık", "Levent Yüksel", "Nil Karaibrahimgil", "Göksel",
            "Nilüfer", "Candan Erçetin", "Bengü", "Ziynet Sali", "manifest", "Gökhan Türkmen",
            "Derya Uluğ", "Sıla", "Demet Akalın", "Serdar Ortaç", "Rafet El Roman", "İrem Derici"
        ],
        international: [
            "Dua Lipa", "Taylor Swift", "Olivia Dean", "Harry Styles", "Adele", "Ed Sheeran",
            "Sabrina Carpenter", "Miley Cyrus", "Bruno Mars", "The Weeknd", "Lady Gaga", "Coldplay",
            "Sia", "Billie Eilish", "Olivia Rodrigo", "Kylie Minogue", "Madonna", "Michael Jackson",
            "George Michael", "Lorde", "Tate McRae", "Chappell Roan", "RAYE", "Troye Sivan"
        ],
        spotifyGenre: "pop"
    )

    private static let rock = Entry(
        turkish: [
            "Duman", "maNga", "Mor ve Ötesi", "Şebnem Ferah", "Teoman", "Athena", "Kargo",
            "Pinhani", "Haluk Levent", "Gripin", "Yüksek Sadakat", "Hayko Cepkin", "Emre Aydın",
            "Feridun Düzağaç", "Özlem Tekin", "Kurban", "Zakkum", "Bulutsuzluk Özlemi",
            "Seksendört", "Pilli Bebek", "Kolpa", "Dedublüman", "Ogün Sanlısoy"
        ],
        international: [
            "The Killers", "Queen", "Foo Fighters", "Arctic Monkeys", "Muse", "Red Hot Chili Peppers",
            "U2", "The Rolling Stones", "Radiohead", "Linkin Park", "Green Day", "Pearl Jam", "Oasis",
            "Nirvana", "Led Zeppelin", "Pink Floyd", "Fleetwood Mac", "The Beatles", "David Bowie",
            "The Police", "Dire Straits", "The Cranberries", "Kings of Leon", "R.E.M."
        ],
        spotifyGenre: "rock"
    )

    private static let loFi = Entry(
        turkish: [
            "Nilipek.", "Canozan", "Kalben", "Birkan Nasuhoğlu", "Islandman", "Ekin Beril",
            "Deniz Tekin", "Lin Pesto", "Fikri Karayel"
        ],
        international: [
            "Nujabes", "Jinsang", "potsu", "idealism", "Kupla", "Tomppabeats", "SwuM",
            "Sleepy Fish", "Philanthrope", "bsd.u", "Saib", "Birocratic", "J Dilla",
            "Uyama Hiroto", "Joji", "Powfu", "In Love With A Ghost", "L'indécis"
        ],
        hasTurkishScene: false
    )

    private static let jazz = Entry(
        turkish: [
            "Karsu", "Jülide Özçelik", "Birsen Tezer", "Fatih Erkoç", "Kerem Görsev",
            "Ayhan Sicimoğlu", "Sibel Köse", "Elif Çağlar", "İlhan Erşahin", "Bergüzar Korel",
            "Evrencan Gündüz", "Önder Focan"
        ],
        international: [
            "Laufey", "Norah Jones", "Miles Davis", "Nina Simone", "Ella Fitzgerald",
            "Louis Armstrong", "Chet Baker", "Billie Holiday", "Gregory Porter", "Diana Krall",
            "Dave Brubeck", "John Coltrane", "Frank Sinatra", "Melody Gardot", "Jamie Cullum",
            "Bill Evans", "Stan Getz", "Nat King Cole", "Duke Ellington", "Samara Joy"
        ]
    )

    private static let classical = Entry(
        turkish: [
            "Fazıl Say", "İdil Biret", "Gülsin Onay", "Tuluyhan Uğurlu", "Anjelika Akbar",
            "Cihat Aşkın"
        ],
        international: [
            "Ludovico Einaudi", "Max Richter", "Yiruma", "Ólafur Arnalds", "Lang Lang", "Yo-Yo Ma",
            "HAUSER", "Frédéric Chopin", "Claude Debussy", "Erik Satie", "Johann Sebastian Bach",
            "Ludwig van Beethoven", "Wolfgang Amadeus Mozart", "Antonio Vivaldi",
            "Pyotr Ilyich Tchaikovsky", "Khatia Buniatishvili", "Víkingur Ólafsson", "Hilary Hahn",
            "Alexis Ffrench"
        ]
    )

    private static let hipHop = Entry(
        turkish: [
            "Ceza", "Sagopa Kajmer", "Şanışer", "Gazapizm", "Ezhel", "Norm Ender", "Hidra",
            "Allame", "Ados", "Kamufle", "Tepki", "Sokrat St", "Şehinşah", "Kolera", "Saian",
            "Motive", "Murda", "Eypio", "Mode XL", "Defkhan", "Da Poet"
        ],
        international: [
            "Ms. Lauryn Hill", "Outkast", "A Tribe Called Quest", "De La Soul", "The Roots",
            "Common", "Kendrick Lamar", "J. Cole", "Mac Miller", "Kid Cudi", "Missy Elliott",
            "Lupe Fiasco", "Run–D.M.C.", "Black Eyed Peas", "Will Smith", "Macklemore", "Nas",
            "Eminem", "Beastie Boys", "Fugees", "Gang Starr", "Little Simz", "Loyle Carner"
        ]
    )

    private static let electronic = Entry(
        turkish: turkishElectronic,
        international: [
            "Daft Punk", "Avicii", "Calvin Harris", "The Chemical Brothers", "Justice", "ODESZA",
            "Kygo", "M83", "Röyksopp", "Flume", "Disclosure", "Gorillaz", "Fred again..",
            "Jamie xx", "Moby", "Swedish House Mafia", "Zedd", "Bonobo", "Massive Attack", "Air",
            "Kavinsky", "Fatboy Slim", "The Prodigy", "RÜFÜS DU SOL"
        ],
        spotifyGenre: "electronic"
    )

    private static let turkishElectronic = [
        "Mahmut Orhan", "Burak Yeter", "Ilkay Sencan", "Ummet Ozcan", "Islandman", "Mercan Dede",
        "Jakuzi", "Portecho", "Bedük", "BaBa ZuLa"
    ]

    private static let indie = Entry(
        turkish: [
            "Büyük Ev Ablukada", "Yüzyüzeyken Konuşuruz", "Adamlar", "Dolu Kadehi Ters Tut",
            "Nilipek.", "Son Feci Bisiklet", "Kalben", "Jakuzi", "Canozan", "Madrigal",
            "Dedublüman", "Perdenin Ardındakiler", "Ufuk Beydemir", "Palmiyeler", "Gaye Su Akyol",
            "Deniz Tekin", "Evdeki Saat", "Lin Pesto", "Hedonutopia", "Kaan Boşnak",
            "Emir Can İğrek", "Cihan Mürtezaoğlu", "Melike Şahin", "KÖFN", "Sena Şener"
        ],
        international: [
            "Tame Impala", "The xx", "Phoebe Bridgers", "Mac DeMarco", "Vampire Weekend",
            "The Strokes", "Bon Iver", "Cigarettes After Sex", "Beach House", "The National",
            "Clairo", "Florence + The Machine", "Men I Trust", "TV Girl", "Wallows", "Alvvays",
            "Phoenix", "MGMT", "Foster The People", "The Marías", "Big Thief", "Mitski",
            "Two Door Cinema Club", "Glass Animals"
        ],
        spotifyGenre: "indie"
    )

    private static let rnb = Entry(
        turkish: [
            "Emir Taha", "Nova Norda", "Ekin Beril", "Zeynep Bastık", "BEGE", "Atiye",
            "Kenan Doğulu", "Hadise", "Sena Şener", "Mabel Matiz"
        ],
        international: [
            "SZA", "Frank Ocean", "Alicia Keys", "Miguel", "H.E.R.", "Daniel Caesar", "John Legend",
            "USHER", "Beyoncé", "Brandy", "Khalid", "Snoh Aalegra", "Jorja Smith", "Erykah Badu",
            "D'Angelo", "Ne-Yo", "TLC", "Mary J. Blige", "Aaliyah", "Boyz II Men", "GIVĒON",
            "Victoria Monét", "Sade", "Cleo Sol"
        ],
        spotifyGenre: "r&b"
    )

    private static let country = Entry(
        turkish: [
            "Bülent Ortaçgil", "Yeni Türkü", "Ezginin Günlüğü", "Zülfü Livaneli", "Fikret Kızılok",
            "Haluk Levent", "Volkan Konak", "Yaşar"
        ],
        international: [
            "Johnny Cash", "Dolly Parton", "Chris Stapleton", "Kacey Musgraves", "Luke Combs",
            "Zach Bryan", "Shania Twain", "Willie Nelson", "Lainey Wilson", "Tim McGraw",
            "Carrie Underwood", "Keith Urban", "Brandi Carlile", "John Denver", "Kenny Rogers",
            "The Chicks", "Miranda Lambert", "Tyler Childers", "Patsy Cline"
        ],
        hasTurkishScene: false,
        spotifyGenre: "country"
    )

    private static let metal = Entry(
        turkish: [
            "Pentagram", "Almora", "Kurban", "Hayko Cepkin", "Murder King", "Ogün Sanlısoy",
            "Çilekeş", "maNga"
        ],
        international: [
            "Metallica", "Iron Maiden", "Black Sabbath", "Nightwish", "Judas Priest", "Megadeth",
            "System Of A Down", "Rammstein", "Slipknot", "Dio", "Evanescence", "In Flames",
            "Disturbed", "Ghost", "Within Temptation", "Ozzy Osbourne", "Motörhead", "Korn",
            "Deftones", "Opeth", "Sabaton", "Dream Theater"
        ],
        spotifyGenre: "metal"
    )

    private static let kPop = Entry(
        turkish: [
            "manifest", "Hadise", "Edis", "Zeynep Bastık", "Simge", "Aleyna Tilki", "Atiye"
        ],
        international: [
            "BTS", "BLACKPINK", "NewJeans", "TWICE", "Stray Kids", "IU", "aespa", "LE SSERAFIM",
            "SEVENTEEN", "Red Velvet", "EXO", "IVE", "i-dle", "ILLIT", "TOMORROW X TOGETHER",
            "ITZY", "Girls' Generation", "NMIXX", "BIGBANG", "MAMAMOO", "ATEEZ", "ENHYPEN",
            "ROSÉ", "Jung Kook"
        ],
        hasTurkishScene: false
    )

    private static let reggae = Entry(
        turkish: ["Sattas", "Athena", "Luxus", "BaBa ZuLa"],
        international: [
            "Bob Marley & The Wailers", "Jimmy Cliff", "UB40", "Toots & The Maytals",
            "Damian Marley", "Ziggy Marley", "Protoje", "Chronixx", "Peter Tosh", "Shaggy",
            "Steel Pulse", "Inner Circle", "Sean Paul", "Koffee", "Dennis Brown",
            "Gregory Isaacs", "Burning Spear", "Third World", "SOJA", "Maxi Priest"
        ],
        hasTurkishScene: false,
        spotifyGenre: "reggae"
    )

    private static let blues = Entry(
        turkish: [
            "Yavuz Çetin", "Can Gox", "Evrencan Gündüz", "Erkin Koray", "Bulutsuzluk Özlemi",
            "Ayyuka"
        ],
        international: [
            "B.B. King", "Muddy Waters", "Eric Clapton", "Joe Bonamassa", "Gary Clark Jr.",
            "Stevie Ray Vaughan", "John Lee Hooker", "Etta James", "Howlin' Wolf",
            "The Black Keys", "Buddy Guy", "Albert King", "Tedeschi Trucks Band", "Robert Cray",
            "Beth Hart", "Gary Moore", "Bonnie Raitt", "Ray Charles", "Keb' Mo'", "Larkin Poe",
            "Rory Gallagher"
        ]
    )

    private static let soul = Entry(
        turkish: [
            "Melike Şahin", "Birsen Tezer", "Ceylan Ertem", "Kalben", "Göksel", "Şevval Sam",
            "Jehan Barbur", "Candan Erçetin", "Sezen Aksu", "Sertab Erener", "Karsu", "Işın Karaca"
        ],
        international: [
            "Marvin Gaye", "Aretha Franklin", "Stevie Wonder", "Otis Redding", "Al Green",
            "Bill Withers", "Sam Cooke", "Amy Winehouse", "Leon Bridges", "Michael Kiwanuka",
            "Etta James", "Olivia Dean", "The Temptations", "Curtis Harding", "Curtis Mayfield",
            "Gladys Knight & The Pips", "Isaac Hayes", "Charles Bradley", "Black Pumas",
            "Nina Simone", "Thee Sacred Souls", "Dionne Warwick", "The Supremes"
        ],
        spotifyGenre: "soul"
    )

    private static let funk = Entry(
        turkish: [
            "Altın Gün", "Derya Yıldırım & Grup Şimşek", "Kit Sebastian", "Lalalar",
            "Barış Manço", "Evrencan Gündüz", "Ayyuka", "Özdemir Erdoğan", "Islandman",
            "Erkin Koray"
        ],
        international: [
            "James Brown", "Earth, Wind & Fire", "Parliament", "Prince", "Kool & The Gang",
            "Stevie Wonder", "CHIC", "Sly & The Family Stone", "Jamiroquai", "Vulfpeck",
            "Bruno Mars", "The Meters", "Rick James", "Bootsy Collins", "Cory Wong",
            "Tower Of Power", "The Isley Brothers", "Average White Band", "Commodores",
            "Ohio Players", "Funkadelic", "Silk Sonic", "Mark Ronson", "Parcels"
        ]
    )

    private static let punk = Entry(
        turkish: ["Athena", "Rashit", "Cemiyette Pişiyorum", "Kurban", "Duman"],
        international: [
            "Ramones", "The Clash", "Green Day", "blink-182", "The Offspring", "Sex Pistols",
            "Rancid", "Bad Religion", "NOFX", "Social Distortion", "Paramore", "Sum 41", "IDLES",
            "Fontaines D.C.", "Buzzcocks", "Blondie", "Rise Against", "Misfits",
            "Dropkick Murphys", "Fall Out Boy", "Patti Smith", "Jimmy Eat World"
        ],
        spotifyGenre: "punk"
    )

    private static let folk = Entry(
        turkish: [
            "Yeni Türkü", "Ezginin Günlüğü", "Zülfü Livaneli", "Bülent Ortaçgil",
            "Kardeş Türküler", "Fikret Kızılok", "Erkan Oğur", "Neşet Ertaş", "Selda Bağcan",
            "Kazım Koyuncu", "Volkan Konak", "Cihan Mürtezaoğlu", "Hüsnü Arkan", "Edip Akbayram"
        ],
        international: internationalFolk,
        spotifyGenre: "folk"
    )

    private static let internationalFolk = [
        "Bob Dylan", "Simon & Garfunkel", "Joni Mitchell", "Nick Drake", "The Lumineers",
        "Fleet Foxes", "Noah Kahan", "Bon Iver", "Iron & Wine", "Joan Baez", "José González",
        "The Tallest Man On Earth", "Gregory Alan Isakov", "Mumford & Sons", "First Aid Kit",
        "Leonard Cohen", "Sufjan Stevens", "Of Monsters and Men", "Ben Howard", "Laura Marling",
        "Damien Rice", "The Paper Kites", "Novo Amor"
    ]

    private static let disco = Entry(
        turkish: [
            "Ajda Pekkan", "Nilüfer", "Nükhet Duru", "Füsun Önal", "Erol Evgin", "Zerrin Özer",
            "Seyyal Taner", "Yeliz", "Sezen Aksu", "Tanju Okan", "Hande Yener", "Barış Manço"
        ],
        international: [
            "ABBA", "Bee Gees", "Donna Summer", "CHIC", "Gloria Gaynor", "Boney M.",
            "Earth, Wind & Fire", "Sister Sledge", "KC & The Sunshine Band", "Village People",
            "Diana Ross", "Sylvester", "Kylie Minogue", "Jessie Ware", "Purple Disco Machine",
            "The Trammps", "Cerrone", "Thelma Houston", "Hot Chocolate", "Chaka Khan",
            "Giorgio Moroder", "Sophie Ellis-Bextor", "The Jacksons"
        ]
    )

    private static let techno = Entry(
        turkish: turkishElectronic,
        international: [
            "Charlotte de Witte", "Carl Cox", "Jeff Mills", "Paul Kalkbrenner", "Boris Brejcha",
            "Adam Beyer", "Amelie Lens", "Stephan Bodzin", "Richie Hawtin", "Moderat",
            "Nina Kraviz", "Kraftwerk", "Underworld", "Anyma", "ARTBAT", "Monolink", "Tale Of Us",
            "Ben Böhmer", "Kölsch", "Laurent Garnier", "Reinier Zonneveld"
        ],
        hasTurkishScene: false
    )

    private static let house = Entry(
        turkish: turkishElectronic,
        international: [
            "Disclosure", "Frankie Knuckles", "Kaskade", "Black Coffee", "MK", "Duke Dumont",
            "Robin Schulz", "FISHER", "Purple Disco Machine", "CamelPhat", "Mr. Fingers",
            "Roger Sanchez", "Masters At Work", "Gorgon City", "Peggy Gou", "Moloko",
            "Armand Van Helden", "Eric Prydz", "Nora En Pure", "Basement Jaxx", "Robin S",
            "Crystal Waters", "Inner City", "Lost Frequencies"
        ],
        hasTurkishScene: false
    )

    private static let trance = Entry(
        turkish: turkishElectronic,
        international: [
            "Armin van Buuren", "Above & Beyond", "Tiësto", "Paul van Dyk", "ATB", "Ferry Corsten",
            "Gareth Emery", "Cosmic Gate", "Aly & Fila", "Dash Berlin", "Markus Schulz",
            "Andrew Rayel", "Chicane", "Robert Miles", "Paul Oakenfold", "Solarstone", "Darude",
            "Ilan Bluestone"
        ],
        hasTurkishScene: false
    )

    private static let dubstep = Entry(
        turkish: turkishElectronic,
        international: [
            "Skrillex", "Burial", "Benga", "Skream", "Rusko", "Flux Pavilion", "Zeds Dead",
            "Excision", "SBTRKT", "James Blake", "Mount Kimbie", "Nero", "Knife Party",
            "ILLENIUM", "Magnetic Man", "Subtronics", "Virtual Riot", "Seven Lions", "Katy B"
        ],
        hasTurkishScene: false
    )

    private static let ambient = Entry(
        turkish: [
            "Mercan Dede", "Islandman", "Ah! Kosmos", "Erkan Oğur", "Tuluyhan Uğurlu",
            "Göksel Baktagir", "İncesaz"
        ],
        international: [
            "Brian Eno", "Aphex Twin", "Stars Of The Lid", "Tycho", "Hammock", "Nils Frahm",
            "Boards of Canada", "Ólafur Arnalds", "Jon Hopkins", "Marconi Union", "Harold Budd",
            "Loscil", "Helios", "Carbon Based Lifeforms", "Hiroshi Yoshimura",
            "A Winged Victory for the Sullen", "Sigur Rós", "The Album Leaf", "Goldmund",
            "Explosions In The Sky", "Kiasmos"
        ],
        hasTurkishScene: false
    )

    private static let acoustic = Entry(
        turkish: [
            "Pinhani", "Kalben", "Canozan", "Emir Can İğrek", "Yaşar", "Feridun Düzağaç",
            "Cem Adrian", "Birkan Nasuhoğlu", "Deniz Tekin", "Bülent Ortaçgil", "Fikri Karayel",
            "Göksel", "Zeynep Bastık", "Halil Sezai", "Toygar Işıklı", "Mehmet Erdem",
            "Gökhan Türkmen", "Koray Avcı", "Nilipek."
        ],
        international: [
            "Jack Johnson", "Ed Sheeran", "James Bay", "Passenger", "Damien Rice", "Ben Howard",
            "John Mayer", "Norah Jones", "Jason Mraz", "Tracy Chapman", "James Taylor", "Vance Joy",
            "José González", "Lewis Capaldi", "Eva Cassidy", "Matt Corby", "Colbie Caillat",
            "Ray LaMontagne", "Dermot Kennedy", "Birdy", "Angus & Julia Stone", "KT Tunstall",
            "Tom Odell", "Kings of Convenience"
        ]
    )

    private static let latin = Entry(
        turkish: [
            "Ayhan Sicimoğlu", "Atiye", "Kenan Doğulu", "Mustafa Sandal", "Serdar Ortaç", "Hadise"
        ],
        international: [
            "Shakira", "Bad Bunny", "KAROL G", "Juanes", "Carlos Vives", "J Balvin", "ROSALÍA",
            "Marc Anthony", "Luis Fonsi", "Gipsy Kings", "Buena Vista Social Club", "Celia Cruz",
            "Enrique Iglesias", "Ozuna", "Rauw Alejandro", "Natalia Lafourcade", "Manu Chao",
            "Maluma", "Ricky Martin", "Daddy Yankee", "Camila Cabello", "Santana", "Kali Uchis",
            "Jorge Drexler"
        ],
        hasTurkishScene: false,
        spotifyGenre: "latin"
    )

    private static let afrobeat = Entry(
        turkish: ["BaBa ZuLa", "Altın Gün", "Lalalar", "Islandman", "Ayyuka"],
        international: [
            "Fela Kuti", "Burna Boy", "Wizkid", "Tems", "Rema", "Tony Allen", "Femi Kuti",
            "Antibalas", "Ebo Taylor", "Ayra Starr", "Davido", "Asake", "Mr Eazi",
            "Angélique Kidjo", "Tyla", "Yemi Alade", "CKay", "Omah Lay", "Fireboy DML",
            "Kizz Daniel", "Tiwa Savage", "Adekunle Gold"
        ],
        hasTurkishScene: false
    )

    private static let turkishFolk = Entry(
        turkish: [
            "Neşet Ertaş", "Aşık Veysel", "Arif Sağ", "Erkan Oğur", "Musa Eroğlu",
            "Sabahat Akkiraz", "Belkıs Akkale", "Yavuz Bingöl", "Kardeş Türküler", "Cengiz Özkan",
            "Erdal Erzincan", "Tolga Sağ", "Volkan Konak", "Kubat", "Selda Bağcan",
            "Ali Ekber Çiçek", "Aşık Mahzuni Şerif", "Kazım Koyuncu", "Özay Gönlüm",
            "Bedia Akartürk", "Emel Taşçıoğlu", "Hüseyin Turan"
        ],
        international: internationalFolk
    )

    private static let turkishClassical = Entry(
        turkish: [
            "Zeki Müren", "Müzeyyen Senar", "Münir Nurettin Selçuk", "Safiye Ayla", "Bülent Ersoy",
            "Emel Sayın", "Muazzez Ersoy", "Muazzez Abacı", "Zekai Tunca", "Ahmet Özhan",
            "Nesrin Sipahi", "Hamiyet Yüceses", "Umut Akyürek", "İncesaz", "Melihat Gülses",
            "Behiye Aksoy", "Dilek Türkan", "Gönül Akkor"
        ],
        international: [
            "Ludovico Einaudi", "Max Richter", "Yiruma", "Frédéric Chopin", "Claude Debussy",
            "Erik Satie", "Johann Sebastian Bach", "Ludwig van Beethoven", "Antonio Vivaldi"
        ]
    )

    private static let arabesque = Entry(
        turkish: [
            "Müslüm Gürses", "Orhan Gencebay", "Ferdi Tayfur", "İbrahim Tatlıses", "Ebru Gündeş",
            "Kibariye", "Bergen", "Hakan Altun", "Cengiz Kurtoğlu", "Hakkı Bulut", "Gökhan Güney",
            "Mahsun Kırmızıgül", "Özcan Deniz", "Ümit Besen", "Yıldız Tilbe", "Azer Bülbül",
            "Güllü", "Selami Şahin", "Coşkun Sabah", "Sibel Can", "Kamuran Akkor"
        ],
        international: [
            "Natacha Atlas", "Loreena McKennitt", "Dead Can Dance", "Beirut", "Yasmin Levy",
            "Buika", "Rachid Taha", "Khaled"
        ]
    )

    private static let anatolianRock = Entry(
        turkish: [
            "Barış Manço", "Cem Karaca", "Erkin Koray", "Moğollar", "Selda Bağcan",
            "Edip Akbayram", "3 Hürel", "Fikret Kızılok", "Ersen ve Dadaşlar", "Altın Gün",
            "Gaye Su Akyol", "BaBa ZuLa", "Derya Yıldırım & Grup Şimşek", "Cahit Berkay",
            "Kurtalan Ekspres", "Barış Akarsu"
        ],
        international: [
            "Khruangbin", "Tame Impala", "The Doors", "Jefferson Airplane", "Kikagaku Moyo",
            "King Gizzard & The Lizard Wizard", "Pink Floyd", "Allah-Las", "Santana", "Cream",
            "Jimi Hendrix", "Temples"
        ]
    )
}
