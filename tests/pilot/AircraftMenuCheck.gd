extends RefCounted

# Synthetic in-memory hangar. No pilot files or controller are accessed.
func run(suite):
	var sim=suite.sim
	var deck=suite.deck
	var original=sim.saves.airframes
	var index=sim.saves.index
	var original_size=deck.size
	var frames=[]
	for i in 32:
		var frame=original[0].duplicate(true)
		frame.id="fixture"+str(i)
		frame.name="Wide aircraft build %02d"%i
		frames.append(frame)
	sim.saves.airframes=frames
	sim.saves.index=0
	for dimensions in [Vector2(1280,720),Vector2(1920,1080)]:
		deck.size=dimensions
		await suite.draw_page("aircraft")
		var screen=Rect2(Vector2.ZERO,dimensions)
		var ids=[]
		for cid in sim.Fleet.ORDER+sim.Fleet.WHOOP_ORDER:ids.append("fleet/"+cid)
		for i in 32:ids.append("saved/"+str(i))
		for id in ids:
			var rect=deck.rect_for(id)
			suite.expect(rect.has_area() and screen.encloses(rect),"Aircraft target on screen "+id)
			for target in deck.targets:
				if target[1]!=id:
					suite.expect(not rect.intersects(target[0]),"Aircraft targets separate "+id+" / "+target[1])
			if id.begins_with("fleet/"):
				suite.expect(deck.label_in(sim.Fleet.short_label(id.trim_prefix("fleet/")),rect).has_area(),"Preset full label "+id)
			if id.begins_with("saved/"):
				var i=id.trim_prefix("saved/").to_int()
				suite.expect(deck.label_in(frames[i].name,rect).has_area(),"Aircraft full label "+id)
		# Changing pages clears targets immediately, before the next draw.
		var stale=deck.rect_for("saved/31").get_center()
		sim.navigate("bench")
		deck.activate(stale)
		suite.expect(sim.page=="bench" and sim.saves.index==0,"Stale aircraft click ignored")
		sim.navigate("aircraft")
	sim.saves.airframes=original
	sim.saves.index=index
	deck.size=original_size
	sim.navigate("home")
