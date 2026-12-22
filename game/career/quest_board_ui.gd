extends RefCounted
## Draw only on opening the board. Old records, discovery tracks and filters remain distinct.
static func draw(book)->void:
	var completed:=0
	for row in book.sport_quest_rows:
		if row.done:completed+=1
	book.summary.text="Спортивные задания · %d из %d"%[completed,book.sport_quest_rows.size()]
	book.action(book.list,"← К обычным достижениям",book.toggle_sport_quests.bind(false))
	for row in book.sport_quest_rows:
		var box=book.card(book.list)
		book.text_label(box,str(row.title),21)
		book.text_label(box,str(row.condition),17,book.MUTED)
		if not str(row.hint).is_empty():book.text_label(box,str(row.hint),17,book.MUTED)
		if row.done:
			book.text_label(box,"Выполнено · получено %d ₽"%int(row.paid) if row.paid>0 else "Выполнено · без дополнительной выплаты",17)
		else:
			book.progress_bar(box,float(row.progress),float(row.target))
			book.text_label(box,"%d / %d · награда %d ₽"%[row.progress,row.target,row.reward],17)
