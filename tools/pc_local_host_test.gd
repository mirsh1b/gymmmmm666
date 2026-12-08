extends SceneTree
const Host=preload("res://pc_local_host.gd")
func _initialize() -> void:
	var failures:=0
	for address in ["26.12.1.2","192.168.1.5","10.0.0.2","127.0.0.1","100.64.1.2","172.31.0.9"]:
		if not Host.valid_address(address):
			failures+=1
	for address in ["0.0.0.0","8.8.8.8","172.32.0.1","::1","26.999.1.2","bad"]:
		if Host.valid_address(address):
			failures+=1
	if not Host.addresses().has("127.0.0.1"):
		failures+=1
	var h:=Host.new()
	if h.available() and not OS.get_name()=="Windows":
		failures+=1
	h.free()
	print("Local host controller tests: ",failures," failures")
	quit(0 if failures==0 else 1)
