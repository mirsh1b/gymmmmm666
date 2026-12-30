extends RefCounted
# Stable saved hairstyle IDs; source D7 currently has bald and cropped groom.
const STYLE_NAMES=["Без волос","Buzz cut","Crew cut","French crop","Боковой пробор","Slick back","Quiff","Undercut","Кудри","Ирокез","Короткий зачёс","Объёмная укладка","Асимметричная чёлка","Удлинённые пряди","Неформальные длинные","Асимметричные длинные"]
const FACE_NAMES=["Классическое","Широкая челюсть","Удлинённый овал","Выраженный подбородок","Узкое лицо","Мягкие скулы","Атлетическое угловатое","Широкий нос"]
const BEARD_NAMES=["Гладко выбрит","Щетина","Усы","Эспаньолка","Полная борода"]
static func choice(value:Variant,count:int)->int:
	return clampi(int(value),0,count-1) if (value is int or (value is float and is_finite(value) and floorf(value)==value)) else 0
