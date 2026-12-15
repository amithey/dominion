extends RefCounted
## Short localized confirmations for installed system voices. Advisors read
## the actual English HUD text. Country IDs follow nation_registry.gd.
const LANG := {
	"usa":"en","uk":"en","australia":"en","nigeria":"en","south_sudan":"en",
	"india":"hi","china":"zh","iran":"fa","germany":"de","russia":"ru",
	"japan":"ja","turkiye":"tr","israel":"he","ukraine":"uk","france":"fr",
	"netherlands":"nl","italy":"it","brazil":"pt","pakistan":"ur",
	"south_korea":"ko","north_korea":"ko","ethiopia":"am","indonesia":"id",
	"afghanistan":"fa","saudi":"ar","egypt":"ar","iraq":"ar","syria":"ar",
	"sudan":"ar","yemen":"ar","houthis":"ar"
}
const LINES := {
	"en":["Standing by.","Understood.","Ready.","Copy that.","Awaiting orders.","Confirmed."],
	"he":["מוכנים.","קיבלנו.","ממתינים לפקודה.","הבנו."],
	"de":["Bereit.","Verstanden."],"fr":["Prêts.","Bien reçu."],
	"ru":["Готовы.","Понял."],"uk":["Готові.","Зрозуміло."],
	"ar":["جاهزون.","مفهوم."],"fa":["آماده‌ایم.","متوجه شدم."],
	"tr":["Hazırız.","Anlaşıldı."],"zh":["准备就绪。","收到。"],
	"ja":["準備完了。","了解。"],"ko":["준비 완료.","알겠습니다."],
	"hi":["तैयार हैं।","समझ गए।"],"ur":["ہم تیار ہیں۔","سمجھ گئے۔"],
	"nl":["Klaar.","Begrepen."],"pt":["Prontos.","Entendido."],
	"it":["Pronti.","Ricevuto."],"am":["ዝግጁ ነን።","ተረድተናል።"],
	"id":["Siap.","Dimengerti."]
}

static func language(id: String, local: bool) -> String:
	return LANG.get(id,"en") if local else "en"

static func line(lang: String, order: bool, variation: int) -> String:
	var phrases: Array = LINES[lang]
	return phrases[2 * (variation % (phrases.size() >> 1)) + int(order)]
