@tool
class_name EnemySpawn
extends Marker3D
## 敵人出生點。在編輯器裡拖曳這個節點就能調整敵人位置；
## 底下的 Marker3D 子節點是巡邏路徑點（可自行增減）。

## 敵人種類：rifle 步槍兵、shotgun 散彈兵、sniper 狙擊手
@export_enum("rifle", "shotgun", "sniper") var kind: String = "rifle"
## 勾選後敵人不會移動（例如站在瞭望塔上的狙擊手）
@export var stationary := false


func _ready() -> void:
	gizmo_extents = 0.8
