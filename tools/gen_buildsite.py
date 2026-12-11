# 生成「搭建场地」：Workspace.EFA_Greybox.BuildSite（Rojo .model.json）
# 运行：python3 tools/gen_buildsite.py
import json, math
OUT = '/mnt/project-files/efa-greybox/src/buildsite/BuildSite.model.json'
OX, OY, OZ = 0, 0, -1000          # 积木块范围的中心（地面）
FW, FH, FD = 192, 60, 192         # 范围大小
X0, Z0 = OX - FW/2, OZ - FD/2     # 范围的西南角

def rgb(r,g,b): return [r/255,g/255,b/255]
KINDS = {
  'Floor': (rgb(96,100,108),'SmoothPlastic'), 'Wall': (rgb(178,172,162),'SmoothPlastic'),
  'Platform': (rgb(78,86,100),'SmoothPlastic'), 'Bounce': (rgb(255,120,20),'Neon'),
  'Soft': (rgb(240,220,90),'Fabric'), 'Hazard': (rgb(230,40,40),'Neon'), 'Line': (rgb(80,83,90),'SmoothPlastic'),
}
CAP_YELLOW = rgb(250,205,70)

def attrs(d):
    out = {}
    for k,v in d.items():
        if isinstance(v,bool): out[k]={'Bool':v}
        elif isinstance(v,(int,float)): out[k]={'Float64':float(v)}
        else: out[k]={'String':str(v)}
    return {'Attributes': out}

def cf(x,y,z, rot=None):
    o = rot or [[1,0,0],[0,1,0],[0,0,1]]
    return {'CFrame': {'position':[x,y,z], 'orientation': o}}

def part(name, size, pos, color, material='SmoothPlastic', **kw):
    props = {'Anchored': True, 'Size': list(size), 'CFrame': cf(*pos, kw.pop('rot', None)), 'Color': color,
             'Material': material, 'TopSurface': 'Smooth', 'BottomSurface': 'Smooth'}
    a = kw.pop('attrs', None)
    cls = kw.pop('cls', 'Part')
    children = kw.pop('children', [])
    for k,v in kw.items(): props[k]=v
    if a: props['Attributes'] = attrs(a)
    return {'Name': name, 'ClassName': cls, 'Properties': props, 'Children': children}

def block(name, kind, size, center, a=None, cap=None, shape=None, extra=None, rot=None):
    """和 Blocks.make 一样的结构：Model(Kind) / Collision / Block (+Cap)"""
    color, mat = KINDS[kind]
    cap = (kind == 'Platform') if cap is None else cap
    kids = []
    sx, sy, sz = size
    cx, cy, cz = center
    if shape == 'Cylinder':
        # 圆盘：Cylinder 的轴是 X，转 90° 让它平放
        kids.append(part('Block', [sy, sx, sz], (cx,cy,cz), color, mat, Shape='Cylinder',
                         rot=[[0,-1,0],[1,0,0],[0,0,1]], attrs={'Kind': kind}))
    elif cap and sy > 0.8:
        capT = 0.4
        kids.append(part('Block', [sx, sy-capT, sz], (cx, cy - capT/2, cz), color, mat, attrs={'Kind': kind}, rot=rot))
        kids.append(part('Cap', [sx, capT, sz], (cx, cy + sy/2 - capT/2, cz), CAP_YELLOW, 'SmoothPlastic', attrs={'Kind': kind}, rot=rot))
    else:
        kids.append(part('Block', [sx,sy,sz], (cx,cy,cz), color, mat, attrs={'Kind': kind}, rot=rot))
    if kind == 'Hazard':
        for k in kids: k['Properties']['CanCollide'] = False
    kids += extra or []
    ma = {'Kind': kind}
    ma.update(a or {})
    return {'Name': name, 'ClassName': 'Model', 'Properties': {'Attributes': attrs(ma)},
            'Children': [{'Name':'Collision','ClassName':'Folder','Children':kids},
                         {'Name':'Visual','ClassName':'Folder'}]}

def ghost(name, size, center, color, a, transparency=0.45):
    return part(name, size, center, color, 'SmoothPlastic', Transparency=transparency, CanCollide=False,
                CanQuery=False, CanTouch=False, CastShadow=False, attrs=a)

def billboard(text, sub='', w=14, h=3.5, dist=120, offset=(0,0,0)):
    kids = [{'Name':'Title','ClassName':'TextLabel','Properties':{
        'BackgroundTransparency':1,'Size':{'UDim2':[[1,0],[0.6 if sub else 1,0]]},'TextScaled':True,
        'Font':'GothamBold','TextColor3':[1,1,1],'TextStrokeTransparency':0.3,'Text':text}}]
    if sub:
        kids.append({'Name':'Note','ClassName':'TextLabel','Properties':{
            'BackgroundTransparency':1,'Position':{'UDim2':[[0,0],[0.6,0]]},'Size':{'UDim2':[[1,0],[0.4,0]]},
            'TextScaled':True,'Font':'Gotham','TextColor3':[0.92,0.92,0.92],'TextStrokeTransparency':0.4,'Text':sub}})
    return {'Name':'Label','ClassName':'BillboardGui','Properties':{
        'Size':{'UDim2':[[w,0],[h,0]]},'LightInfluence':0,'MaxDistance':dist,
        'StudsOffset':list(offset)},'Children':kids}

def sign(name, pos, text, sub='', w=14, h=3.5, dist=120):
    return part(name, [1,1,1], pos, [1,1,1], Transparency=1, CanCollide=False, CanQuery=False, CanTouch=False,
                children=[billboard(text, sub, w, h, dist)])

site = []
# 地面
site.append(part('SiteFloor', [280, 2, 300], (OX, OY-1, OZ-30), rgb(96,100,108)))
# 网格：每 4 格一条细线，每 16 格一条亮线
grid = []
for i in range(0, FW+1, 4):
    major = i % 16 == 0
    c = rgb(150,155,165) if major else rgb(118,122,130)
    w = 0.3 if major else 0.12
    x = X0 + i
    grid.append(part(f'GridX{i}', [w, 0.02, FD], (x, OY+0.011, OZ), c, CanCollide=False, CanQuery=False, CanTouch=False, CastShadow=False))
for i in range(0, FD+1, 4):
    major = i % 16 == 0
    c = rgb(150,155,165) if major else rgb(118,122,130)
    w = 0.3 if major else 0.12
    z = Z0 + i
    grid.append(part(f'GridZ{i}', [FW, 0.02, w], (OX, OY+0.011, z), c, CanCollide=False, CanQuery=False, CanTouch=False, CastShadow=False))
# 边上的刻度数字（从西南角算起，单位：格）
for i in range(0, FW+1, 16):
    grid.append(sign(f'NumX{i}', (X0+i, OY+1.2, Z0-3), str(i), w=3, h=1.6, dist=140))
for i in range(16, FD+1, 16):
    grid.append(sign(f'NumZ{i}', (X0-3, OY+1.2, Z0+i), str(i), w=3, h=1.6, dist=140))
site.append({'Name':'Grid','ClassName':'Folder','Children':grid})
# 四个角的高度尺：每 4 格换一种颜色，每 8 格写高度
rulers = []
for (cx, cz) in [(X0, Z0), (X0+FW, Z0), (X0, Z0+FD), (X0+FW, Z0+FD)]:
    for y in range(0, FH, 4):
        col = rgb(250,205,70) if y < 8.5 else (rgb(100,215,120) if y < 20.5 else rgb(80,195,255))
        if (y // 4) % 2: col = [c*0.75 for c in col]
        rulers.append(part(f'Ruler{y}', [0.8, 4, 0.8], (cx, OY+y+2, cz), col, CanCollide=False, CanQuery=False, CastShadow=False))
    for y in range(8, FH+1, 8):
        rulers.append(sign(f'H{y}', (cx, OY+y, cz), f'{y}', w=3, h=1.6, dist=160))
site.append({'Name':'Rulers','ClassName':'Folder','Children':rulers})

# 我的积木块：范围 + 一个示例门 + 一个物资点
frame = ghost('范围', [FW, FH, FD], (OX, OY+FH/2, OZ), rgb(120,170,255), {'BlockFrame': True, '名字': '我的积木块1', '高价值': False, '权重': 8}, transparency=0.94)
door = ghost('门接口', [8, 10, 2], (OX, OY+5, Z0+1), rgb(40,220,90), {'Connector': 'door'})
loot = ghost('物资点', [1.5, 1.5, 1.5], (OX+8, OY+0.75, Z0+12), rgb(255,255,255), {'LootPoint': True}, transparency=0.2)
myblock = {'Name':'我的积木块1','ClassName':'Model','Children':[frame, door, loot]}
site.append({'Name':'MyBlocks','ClassName':'Folder','Children':[myblock]})

# 零件库（场地南边两排）
shelf = []
items = []
def add(title, note, make):
    items.append((title, note, make))
add('平台 4×4', '最常用的落脚点', lambda x,z: block('平台4x4','Platform',(4,2,4),(x,1,z)))
add('平台 6×6', '', lambda x,z: block('平台6x6','Platform',(6,2,6),(x,1,z)))
add('平台 8×8', '', lambda x,z: block('平台8x8','Platform',(8,2,8),(x,1,z)))
add('长平台 12×4', '', lambda x,z: block('长平台12x4','Platform',(12,2,4),(x,1,z)))
add('小落脚点 2×2', '高难度用', lambda x,z: block('小落脚点2x2','Platform',(2,2,2),(x,1,z)))
add('细柱 1×1', '最难的落脚点', lambda x,z: block('细柱','Platform',(1.2,6,1.2),(x,3,z)))
add('圆盘', '直径 6', lambda x,z: block('圆盘','Platform',(6,1.2,6),(x,0.6,z),shape='Cylinder'))
add('弹簧垫', '属性 BounceHeight = 弹多高', lambda x,z: block('弹簧垫','Bounce',(4,0.6,4),(x,0.3,z),{'BounceHeight':22}))
add('软垫', '落上来不扣血', lambda x,z: block('软垫','Soft',(8,0.6,8),(x,0.3,z)))
add('碎裂平台', '踩上去 1.6 秒后消失', lambda x,z: block('碎裂平台','Platform',(4,2,4),(x,1,z),{'Crumble':True}))
add('移动平台', 'MoveAxis X/Y/Z，MoveDist 距离，MovePeriod 周期', lambda x,z: block('移动平台','Platform',(6,1,6),(x,0.5,z),{'MoveAxis':'X','MoveDist':12,'MovePeriod':4,'MovePhase':0}))
add('转盘（一直转）', 'SpinPeriod = 转一圈几秒，站上去跟着转', lambda x,z: block('转盘','Platform',(10,1.2,10),(x,0.6,z),{'SpinPeriod':6,'SpinCarry':True},shape='Cylinder',
    extra=[part('SpinCenter',[0.4,0.4,0.4],(x,0.6,z),[1,1,1],Transparency=1,CanCollide=False,CanQuery=False,CanTouch=False)]))
add('旋转棍子', '碰到就被打飞；SpinPeriod = 一圈几秒', lambda x,z: block('旋转棍子','Hazard',(1.2,1.4,8),(x,1.7,z+4),{'SpinPeriod':3},
    extra=[part('SpinCenter',[0.4,0.4,0.4],(x,1.7,z),[1,1,1],Transparency=1,CanCollide=False,CanQuery=False,CanTouch=False),
           ]))
add('记忆平台', 'MemoryRow 相同的一排里只有一块是真的', lambda x,z: block('记忆平台','Platform',(4,2,4),(x,1,z),{'MemoryRow':1}))
add('墙 16×12', '隔出房间和走廊', lambda x,z: block('墙','Wall',(16,12,2),(x,6,z)))
add('墙 8×12', '', lambda x,z: block('短墙','Wall',(8,12,2),(x,6,z)))
add('门接口', '贴着范围的墙放（绿）', lambda x,z: ghost('门接口',[8,10,2],(x,5,z),rgb(40,220,90),{'Connector':'door'}))
add('管道接口', '贴着范围的墙放（黄）', lambda x,z: ghost('管道接口',[4,3.6,2],(x,1.8,z),rgb(255,200,40),{'Connector':'vent'}))
add('天花板口', '放在范围顶上（青）', lambda x,z: ghost('天花板口',[12,1,12],(x,0.5,z),rgb(60,220,255),{'Connector':'hatch','Face':'U'}))
add('地板口', '放在范围底上（蓝）', lambda x,z: ghost('地板口',[12,1,12],(x,0.5,z),rgb(60,120,255),{'Connector':'hatch','Face':'D'}))
add('物资点', '', lambda x,z: ghost('物资点',[1.5,1.5,1.5],(x,0.75,z),rgb(255,255,255),{'LootPoint':True},transparency=0.2))
add('高价值物资点', '', lambda x,z: ghost('高价值物资点',[1.5,1.5,1.5],(x,0.75,z),rgb(255,210,40),{'LootPoint':True,'High':True},transparency=0.2))
add('紫雾坑·弹簧垫', '次高难度；Depth = 深度', lambda x,z: ghost('紫雾坑弹簧垫',[16,1,16],(x,0.5,z),rgb(150,70,200),{'FogPit':'spring','Depth':16},transparency=0.3))
add('紫雾坑·平台', '最高难度；Depth = 深度', lambda x,z: ghost('紫雾坑平台',[20,1,20],(x,0.5,z),rgb(110,40,170),{'FogPit':'climb','Depth':26},transparency=0.3))
add('跷跷板', '长的方向放南北，别转', lambda x,z: ghost('跷跷板',[6,1,36],(x,0.5,z),rgb(100,215,120),{'SeesawMarker':True,'PivotHeight':5.5},transparency=0.3))

per_row = 13
for i,(title,note,make) in enumerate(items):
    row, col = divmod(i, per_row)
    x = -120 + col * 20
    z = Z0 - 22 - row * 30
    if title in ('紫雾坑·平台','跷跷板','紫雾坑·弹簧垫'):
        pass
    shelf.append(make(x, z))
    shelf.append(sign('牌子'+str(i), (x, 6, z - 7 if title!='跷跷板' else z-20), title, note, w=12, h=3, dist=90))
site.append({'Name':'零件库','ClassName':'Model','Children':shelf})

# 说明牌
site.append(sign('说明', (OX, 14, Z0-8), '搭建场地', '蓝色透明大框 = 积木块范围；从南边的零件库 Ctrl+D 复制零件拖进去', w=40, h=6, dist=300))
site.append(sign('跳跃参考', (OX-60, 10, Z0-8), '跳跃参考（格）', '走路最远 17　冲刺最远 27　最高 8 ｜ 普通 70–80%：走 12–13、冲 19–21、高 5.5–6.5 ｜ 高难度 90–95%：走 15–16、冲 24–25、高 7–7.5', w=46, h=5, dist=300))

out = {'ClassName':'Folder','Children':site}
json.dump(out, open(OUT,'w',encoding='utf-8'), ensure_ascii=False)
print('items', len(items))
