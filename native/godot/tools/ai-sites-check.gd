extends SceneTree
## Exercise the multi-government construction pass, including same-tick projects.
const Kit := preload("res://tools/audit_kit.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var k := Kit.new(self,"ai-sites")
	var w: Node = await k.boot({"map":"island","players":4,"nation":0},"easy",true)
	if w==null:
		quit(k.finish())
		return
	var ai: Node = w.ai
	var first: Dictionary = ai.nations[0]
	var other: Dictionary = ai.nations[1]
	var hq: Dictionary = ai.hq(first.id)
	var second: Dictionary = ai.hq(other.id)
	var sites := []
	for n in ai.nations:
		n.next_build = 500.0
		n.next_train = 500.0
		n.next_defend = 500.0
		n.next_attack = 500.0
		var site: Dictionary = w.place_building("farm",ai.hq(n.id).root.position+Vector3(70,0,0),n.id,false)
		site.ai_build = true
		sites.append(site)
	hq.hp -= 20
	ai._physics_process(.1)
	k.expect(hq.repairing and not second.get("repairing",false),"repair","one capital")
	for site in sites:
		k.expect(site.progress>0,"construction",str(site.owner))
	second.hp -= 10
	first.money = 100000.0
	first.next_build = 0.0
	first.planned_building = "housing"
	var before: int = w.buildings.size()
	ai._physics_process(.1)
	k.expect(second.repairing,"repair","new damage next step")
	k.expect(w.buildings.size()>before and w.buildings.back().owner==first.id and w.buildings.back().progress>0,"construction","new site advances immediately")
	k.clean("runtime","site index")
	quit(k.finish())
