.pragma library
.import "lips.js" as Lips
// What a song talks about, from the words of its lyrics and its title (Spanish, English and
// Portuguese, no accents). "llor*" is a beginning, "adios" the whole word; `:n` its weight (1 if
// absent). Everyday words that only lean one way weigh less. Counted in memory, never stored.

var words = {
    sad: "llor* llant* lagrim* adios trist* dol* duel* sufr* sufri* extran* olvid* soledad solo:0.4 sola:0.4 roto rota rotos romp*:0.5 perdi:0.8 perder* perdid*:0.8 vacio* vacia* muer* murio morir* mori "
        + "herid* herir* ausen* despedi* fuiste:0.8 vas:0.3 falta*:0.6 nunca:0.3 lluvia:0.4 frio:0.4 invierno:0.4 culpa* perdon* arrepent* nostalgi* recuerd*:0.6 lejos:0.5 abandon* cicatri* penas pena "
        + "cry* cried tear tears sad* sorrow* goodbye alone lonel* hurt* broken broke:0.5 heartbreak* pain* miss:0.7 missing:0.8 lost:0.6 gone:0.7 empty die died dying dead:0.7 death grave regret* sorry:0.7 leave:0.4 leaving:0.7 left:0.3 cold:0.4 rain:0.4 bleed* fade*:0.5 without:0.5 "
        + "chor* saudad* sozinh* sofr* tristez* dor dores magoa* partiu:0.7 perdeu solidao esquec* morr*",
    tender: "amor:0.8 amar* amo quiero:0.4 querert* beso* besar* besa* besit* abraz* carino* tern* caric* corazon:0.5 enamor* amad* cielo:0.3 piel:0.4 juntos:0.7 contigo:0.6 siempre:0.3 labios:0.8 mirada:0.5 bonit*:0.5 hermos*:0.7 linda:0.6 "
        + "love:0.7 loving lover:0.7 kiss* darling honey:0.6 sweet*:0.7 tender* heart:0.4 forever:0.6 hold:0.5 arms:0.6 babe:0.4 beautiful:0.7 together:0.6 marry adore* cherish* "
        + "beij* abrac* carinh* paixao apaixon* querid* coracao:0.5 comigo:0.5",
    joy: "feli* alegr* sonri* sonris* risa* reir* rie sol:0.5 cant*:0.5 brill*:0.5 verano:0.7 vida:0.2 libre*:0.6 celebr* suen*:0.2 playa:0.6 gozar* goz* bien:0.2 mejor:0.2 "
        + "happy happi* smil* laugh* sun:0.5 sunshine shine*:0.6 summer:0.7 free:0.4 good:0.2 alive:0.6 joy* bright*:0.5 sing:0.4 wonderful celebrat* fun "
        + "sorri* alegri* verao:0.7 brilh*:0.5",
    party: "fiesta* bail* rumba* perre* disco* dj ritmo:0.8 tequila:0.6 ron:0.5 botella*:0.5 fuego:0.6 salt*:0.6 mano:0.1 manos:0.3 arriba:0.7 mueve* muev* noche:0.1 descontrol* pista:0.8 cumbia salsa sabor* parranda* "
        + "party* danc* club:0.8 floor:0.7 jump* tonight:0.3 beat:0.5 bass:0.6 drink*:0.4 dj hands:0.4 fire:0.5 move:0.4 shake* rhythm boogie weekend turn:0.1 loud:0.4 hey:0.2 "
        + "festa* danc* pular* balada:0.4 batid*",
    rage: "odi* rabi* furia* guerra* grit*:0.8 mata* matar* sangr* infierno* demonio* venganz* golpe* pelea* pelear* traicion* mentir*:0.7 mentira*:0.7 destru* arde*:0.5 quem*:0.4 diablo:0.6 maldi* veneno:0.6 cadenas:0.5 "
        + "hate* rage* fury war:0.8 scream* kill* blood* hell:0.8 devil*:0.6 revenge fight* betray* liar* lies:0.6 lie:0.4 destroy* burn*:0.6 damn:0.5 enemy enemies break:0.3 chains:0.6 monster*:0.7 fear:0.4 riot* rebel* "
        + "raiva* odeio sangue matar* inferno guerra*",
    mystery: "sombra* oscur* secret* misteri* fantasma* luna:0.5 niebla* bruj* hechi* silencio:0.6 espej* suspir*:0.4 embruj* noche:0.2 medianoche susurr* laberint* invisible* sueno:0.3 veneno:0.3 ojos:0.1 "
        + "shadow* dark* secret* myster* ghost* moon:0.5 midnight whisper* mist fog:0.8 witch* spell:0.7 haunt* mirror*:0.7 silence:0.6 strange*:0.6 unknown spirit*:0.5 creep* maze "
        + "sombri* escur* segred* fantasm* neblina feitic* sussurr* espelh*",
    urban: "calle* barrio* flow perreo:0.6 bellaque* gata:0.5 gatas:0.5 cadena:0.5 dinero:0.7 plata:0.5 billete* corillo combo:0.6 parcero* bro mami:0.6 papi:0.4 nena:0.3 rima* rapero* micro:0.5 yerba blunt:0.8 trap* pistola:0.7 bichot* jefe:0.5 bandid* maleante* "
        + "street* hood hustl* money:0.7 cash bitch* nigga* gang* gangsta rap* rhyme* hustle ballin* bling dope whip:0.6 homie* yo:0.4 swag* drip:0.6 trap* ghetto lil:0.5 crib "
        + "quebrada:0.8 favela* grana:0.6 mano:0.2 rolê"
}
// Pairs of words that say what neither says alone.
var phrases = {
    sad: /\b(sin ti|sem voce|without you|let you go|dejarte ir|te vas|te fuiste|me dejaste|you left|no volver\w*|never come back|al final del adios|te extran\w+|miss you|ya no estas|not here anymore)\b/g,
    tender: /\b(te amo|te quiero|love you|eu te amo|a tu lado|by your side|be with you|solo tu|only you|contigo siempre)\b/g,
    party: /\b(manos arriba|hands up|all night|toda la noche|put your hands|let's go|vamos a bailar)\b/g
}
// A genre named by the list or the album she is playing from, or by the title.
var genres = {
    urban: /\b(rap|trap|hip.?hop|reggaet\w+|urban\w*|drill|freestyle|dembow|phonk)\b/, rage: /\b(metal|metalcore|punk|hardcore|grunge|nu.?metal|hard rock)\b/,
    party: /\b(fiesta|party|edm|house|techno|dance|electro\w*|rave|cumbia|salsa)\b/, sad: /\b(sad|triste\w*|llorar|despecho|desamor|heartbreak|breakup|emo)\b/,
    tender: /\b(love songs?|romantic\w*|balad\w*|boleros?|amor|r&b)\b/, calm: /\b(chill\w*|lo.?fi|acoustic|acustic\w*|relax\w*|sleep|dormir|ambient|estudi\w*|focus|concentra\w*|piano|jazz)\b/,
    joy: /\b(happy|feliz|alegr\w*|feel.?good|good vibes|verano|summer)\b/, mystery: /\b(dark\w*|goth\w*|witch\w*|dream.?pop|shoegaze|trip.?hop|halloween)\b/
}

var table = null
function build() {
    table = { whole: {}, starts: {} }
    for (const mood in words)
        for (const item of words[mood].split(" ")) {
            const cut = item.split(":"), w = cut.length > 1 ? Number(cut[1]) : 1
            let word = Lips.plain(cut[0])
            const open = word.endsWith("*")
            if (open) word = word.slice(0, -1)
            const into = open ? table.starts : table.whole
            const key = open ? word.slice(0, 3) : word
            ;(into[key] = into[key] || []).push({ word: word, mood: mood, w: w })
        }
}
// Points per mood in a text, and how many words it has.
function count(text) {
    if (!table) build()
    const t = Lips.plain(text), out = { n: 0, sad: 0, tender: 0, joy: 0, party: 0, rage: 0, mystery: 0, urban: 0 }
    for (const word of t.match(/[a-z]+/g) || []) {
        ++out.n
        const best = {}
        for (const e of table.whole[word] || []) best[e.mood] = Math.max(best[e.mood] || 0, e.w)
        for (const e of table.starts[word.slice(0, 3)] || []) if (word.startsWith(e.word)) best[e.mood] = Math.max(best[e.mood] || 0, e.w)
        for (const m in best) out[m] += best[m]
    }
    for (const m in phrases) out[m] += (t.match(phrases[m]) || []).length
    return out
}
// 0..1 per mood: how much of the text is about it. Few words prove little, hence the floor.
function weigh(counts, floor) {
    const out = {}
    for (const m in words) out[m] = 1 - Math.exp(-100 * counts[m] / Math.max(floor || 70, counts.n) / 2.4)
    return out
}
function genreOf(names) {
    const t = Lips.plain(names), out = {}
    for (const g in genres) out[g] = genres[g].test(t)
    return out
}
