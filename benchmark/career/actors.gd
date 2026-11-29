extends RefCounted
enum {IDLE, WALK, CLIMB, DESK, DINE, SLEEP, CLEAN, BROWSE, CONCERT, PERFORM, QUEUE, REPAIR, REVIEW}
enum {EMPTY_HANDS, FOLIO, SUITCASE, SHOPPING_BAG, CLEANING_CADDY, TOOL_CASE, FIELD_FOLIO}
const SERVICE_COAT := Color("#387b81")
const INSPECTOR_COAT := Color("#76485e")
var material := ShaderMaterial.new()
var linear := false

func make_parts(pieces: Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new().get_mesh_arrays()
	var vertices: PackedVector3Array = box[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = box[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = box[Mesh.ARRAY_INDEX]
	for p: Array in pieces:
		for i in indices:
			surface.set_normal(normals[i])
			surface.set_uv(Vector2(p[0],0))
			surface.add_vertex(vertices[i]*p[2]+p[1])
	var result := surface.commit()
	result.surface_set_material(0,material)
	return result

func carried_mesh() -> ArrayMesh:
	# The top handle is the origin so each object follows the passenger's hand.
	return make_parts([
		[12,Vector3(0,-.28,0),Vector3(.19,.36,.44)],
		[13,Vector3(0,-.018,0),Vector3(.061,.041,.21)],
		[13,Vector3(0,-.070,-.085),Vector3(.044,.10,.04)],
		[13,Vector3(0,-.070,.085),Vector3(.044,.10,.04)],
		[14,Vector3(.097,-.19,0),Vector3(.022,.035,.44)],
		[14,Vector3(.097,-.335,.117),Vector3(.022,.15,.040)]])

func ratchet_mesh() -> ArrayMesh:
	# The socket and handle share the wrist transform with the working arm.
	return make_parts([
		[15,Vector3(0,-.056,.079),Vector3(.066,.078,.22)],
		[16,Vector3(0,-.056,.204),Vector3(.034,.037,.105)],
		[16,Vector3(0,-.055,.274),Vector3(.107,.056,.090)],
		[16,Vector3(0,-.104,.277),Vector3(.059,.072,.055)]])

func mesh() -> ArrayMesh:
	linear = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	# UV marks rigid parts. Local pivots in the shader also rotate their normals.
	var pieces := [
		[0,Vector3(0,0.98,0),Vector3(.43,.61,.25)],
		[1,Vector3(0,1.47,0),Vector3(.30,.36,.28)],
		[2,Vector3(0,1.65,-.025),Vector3(.325,.115,.29)],
		[3,Vector3(-.263,1.085,0),Vector3(.126,.30,.16)],
		[4,Vector3(.263,1.085,0),Vector3(.126,.30,.16)],
		[9,Vector3(-.263,.843,.018),Vector3(.107,.24,.135)],
		[10,Vector3(.263,.843,.018),Vector3(.107,.24,.135)],
		[9,Vector3(-.263,.71,.035),Vector3(.114,.095,.134)],
		[10,Vector3(.263,.71,.035),Vector3(.114,.095,.134)],
		[5,Vector3(-.10,.52,0),Vector3(.16,.35,.21)],
		[6,Vector3(.10,.52,0),Vector3(.16,.35,.21)],
		[7,Vector3(-.10,.185,.02),Vector3(.14,.34,.21)],
		[8,Vector3(.10,.185,.02),Vector3(.14,.34,.21)],
		[7,Vector3(-.10,.065,.09),Vector3(.16,.13,.29)],
		[8,Vector3(.10,.065,.09),Vector3(.16,.13,.29)],
		[11,Vector3(-.071,1.505,.143),Vector3(.036,.030,.019)],
		[11,Vector3(.071,1.505,.143),Vector3(.036,.030,.019)],
		[1,Vector3(0,1.44,.150),Vector3(.057,.056,.046)]]
	var shader := Shader.new()
	shader.code = "shader_type spatial;
		uniform float motion_time;
		varying vec3 garment;
		varying vec2 cloth_position;
		varying float finish_style;
		mat3 pitch(float a) { float c=cos(a),s=sin(a); return mat3(vec3(1,0,0),vec3(0,c,s),vec3(0,-s,c)); }
		mat3 yaw(float a) { float c=cos(a),s=sin(a); return mat3(vec3(c,0,-s),vec3(0,1,0),vec3(s,0,c)); }
		void vertex(){
			int part=int(round(UV.x));
			int packed=int(round(INSTANCE_CUSTOM.a*2048.0));
			int action=(packed/24)%16, carry=packed/384;
			if(packed>=1920){ int stride=(packed-1920)/24; action=stride==3 ? 10 : stride; carry=5; }
			int slot=packed/24;
			bool inspector=(slot>=12 && slot<=15) || slot==28;
			if(inspector){ action=slot==28 ? 12 : (slot==15 ? 10 : slot-12); carry=6; }
			bool reviewing=inspector && action==12;
			bool kneeling=action==11;
			bool technician=carry==5 || kneeling;
			cloth_position=VERTEX.xy;
			finish_style=technician && (part==0 || part==3 || part==4) ? 1.0 : 0.0;
			if(inspector && part==0 && NORMAL.z>.9){finish_style=2.0;}
			if(inspector && part==12 && abs(NORMAL.x)>.9){
				cloth_position=vec2(VERTEX.z/.44+.5,(VERTEX.y+.46)/.36);
				finish_style=reviewing ? 4.0 : 3.0;
			}
			float seed=float(packed%24)*.261799;
			float t=motion_time+seed; float swing=sin(t*6.5);
			float mark=reviewing ? smoothstep(.16,.76,sin(t*1.44)) : 0.0;
			float stroke=reviewing ? mark*sin(t*8.2) : 0.0;
			bool moving=action==1 || action==2; bool sitting=action==3 || action==4 || action==8;
			bool waiting=action==10; bool prop=part>=12;
			float glance=waiting ? smoothstep(.57,.94,sin(t*1.05+seed)) : 0.0;
			float side=(part==3 || part==5 || part==7 || part==9) ? -1.0:1.0;
			float a=0.0; vec3 pivot=vec3(0);
			if(prop){
				vec3 size=carry==5 ? vec3(1.56,.91,1.30) : (carry==2 ? vec3(1.54,1.42,1.05) : (carry==3 ? vec3(1.19,1.11,.70) : (carry==4 ? vec3(1.45,.72,1.04) : vec3(1.0))));
				if(inspector){size=vec3(.54,1.03,.82);}
				VERTEX*=size;
				NORMAL=normalize(NORMAL/size);
				if(reviewing){
					mat3 open_folio=pitch(.70)*yaw(-1.570796);
					VERTEX=open_folio*(VERTEX+vec3(0,.43,.13)); NORMAL=open_folio*NORMAL;
				}
				VERTEX+=vec3(.33,.72,.04);
			}
			bool arm=part==3 || part==4 || part==9 || part==10 || prop;
			if(arm){
				pivot=vec3(side*.25,1.24,0);
				a=moving ? -side*swing*.57 : (sitting ? -.66+sin(t*5.1+side)*.075 : .065*sin(t*1.9+side));
				if(action==4 && side>0.0){a+=.36*sin(t*2.1);}
				if(action==6){a=-.78+side*.36*sin(t*2.9);}
				if(action==7 && side>0.0){a=-.55-.35*sin(t*2.0);}
				if(action==8){a=-.65+.24*sin(t*4.6);}
				if(action==9){a=side<0.0 ? -.95 : -.38-.22*sin(t*3.1);}
				if(waiting && side<0.0){a=-.14-.73*glance;}
				if(carry>0 && side>0.0){a=moving ? .04-swing*.19 : .035;}
				if(kneeling){a=side<0.0 ? -.75 : -1.00-.26*sin(t*3.6);}
				if(reviewing){a=side<0.0 ? -.81+.08*stroke : -.53;}
				if(part==9 || part==10 || prop){
					vec3 elbow=vec3(side*.263,.955,0.0);
					float angle=moving ? -.21-max(0.0,-side*swing)*.42 : (sitting ? -.83+.12*sin(t*5.9+side) : -.12);
					if(action==4 && side>0.0){angle-=.65+.53*sin(t*2.1);}
					if(action==6){angle=-.82+.45*sin(t*2.9);}
					if(action==7 && side>0.0){angle=-.48-.35*sin(t*2.0);}
					if(action==8){angle=-.85+.18*sin(t*4.6+side);}
					if(action==9){angle=side<0.0 ? -1.6 : -.61-.32*sin(t*3.1);}
					if(waiting && side<0.0){angle=-.13-1.0*glance;}
					if(carry>0 && side>0.0){angle=-.11;}
					if(kneeling){angle=side<0.0 ? -.98 : -.62+.42*sin(t*3.6);}
					if(reviewing){angle=side<0.0 ? -1.13+.15*stroke : -.96;}
					mat3 flex=pitch(angle); VERTEX=elbow+flex*(VERTEX-elbow); NORMAL=flex*NORMAL;
				}
			}
			if(part>=5 && part<=8){
				pivot=vec3(side*.10,.69,0);
				a=moving ? side*swing*(action==2 ? .95:.68) : (sitting ? -1.30:0.0);
				if(kneeling){a=side<0.0 ? -1.04 : .08;}
				if(part>=7){
					float k=moving ? max(0.0,-side*swing)*.65 : (sitting ? 1.30:0.0);
					if(kneeling){k=side<0.0 ? 1.03 : 1.48;}
					vec3 knee=vec3(side*.10,.35,0); mat3 bend=pitch(k);
					VERTEX=knee+bend*(VERTEX-knee); NORMAL=bend*NORMAL;
				}
			}
			mat3 bend=pitch(a); VERTEX=pivot+bend*(VERTEX-pivot); NORMAL=bend*NORMAL;
			if(reviewing && arm){
				mat3 reach=yaw(side<0.0 ? .87+.12*stroke : -.32);
				VERTEX=pivot+reach*(VERTEX-pivot); NORMAL=reach*NORMAL;
			}
			if(reviewing && (part==1 || part==2 || part==11)){
				vec3 neck=vec3(0,1.28,0); mat3 nod=pitch(.10+.36*mark);
				VERTEX=neck+nod*(VERTEX-neck); NORMAL=nod*NORMAL;
			}
			if(technician && part==2){VERTEX.z=(VERTEX.z+.02)*1.45+.01;VERTEX.y+=.018;}
			if(part==1 || part==2 || part==11){VERTEX.x+=.022*sin(t*1.5);}
			if(waiting){
				VERTEX.x+=.043*sin(t*.84)*smoothstep(.06,.92,VERTEX.y);
				if(part==1 || part==2 || part==11){
					float h=.24*sin(t*.9+side); float c=cos(h),s=sin(h);
					mat3 look=mat3(vec3(c,0,-s),vec3(0,1,0),vec3(s,0,c))*pitch(.40*glance-.12);
					vec3 neck=vec3(0,1.28,0); VERTEX=neck+look*(VERTEX-neck); NORMAL=look*NORMAL;
				}
			}
			if(action==8 && (arm || part<3 || part==11)){VERTEX.x+=.065*sin(t*2.3)*(VERTEX.y-.6);}
			if(action==9){VERTEX.x+=.10*sin(t*3.1)*VERTEX.y; VERTEX.y+=.035*abs(sin(t*3.1));}
			if(action==6 && (arm || part<3 || part==11)){
				vec3 waist=vec3(0,.74,0); mat3 lean=pitch(.28+.07*sin(t*2.9)); VERTEX=waist+lean*(VERTEX-waist); NORMAL=lean*NORMAL;
			}
			if(kneeling){
				if(arm || part<3 || part==11){
					vec3 waist=vec3(0,.73,0); mat3 lean=pitch(.37+.045*sin(t*3.6));
					VERTEX=waist+lean*(VERTEX-waist); NORMAL=lean*NORMAL;
				}
				VERTEX.y-=.225;
			}
			if(moving){VERTEX.y+=.055*abs(swing);} else if(sitting){VERTEX.y-=.29;}
			else if(action==5){
				float breath=(part==0 || arm) ? .017*sin(t*1.45) : 0.0;
				VERTEX=vec3(-VERTEX.x,.15+VERTEX.z+breath,VERTEX.y-.65); NORMAL=vec3(-NORMAL.x,NORMAL.z,NORMAL.y);
			}
			else{VERTEX.y+=.014*sin(t*2.2)*VERTEX.y;}
			vec3 wear=vec3(.12,.19,.26);
			if(part==1 || part==9 || part==10){wear=mix(vec3(.58,.39,.30),vec3(.89,.70,.52),fract(seed*2.2));}
			if(part==2 || part==11){wear=vec3(.16,.12,.11);}
			if(technician && part==2){wear=vec3(.83,.59,.31);}
			if(part==12){wear=carry==2 ? vec3(.24,.46,.53) : (carry==3 ? vec3(.88,.67,.41) : (carry==4 ? vec3(.45,.65,.53) : vec3(.54,.30,.20)));}
			if(part==12 && carry==5){wear=vec3(.80,.38,.21);}
			if(part==13){wear=vec3(.22,.22,.21);}
			if(part==14){wear=carry==4 ? vec3(.93,.83,.58) : (carry==3 ? vec3(.56,.37,.22) : vec3(.76,.68,.46));}
			if(inspector && part==12){wear=vec3(.36,.23,.19);}
			if(inspector && (part==13 || part==14)){wear=vec3(.71,.55,.34);}
			if(part==15){wear=vec3(.90,.55,.24);}
			if(part==16){wear=vec3(.84,.88,.83);}
			garment=part==0 || part==3 || part==4 ? INSTANCE_CUSTOM.rgb : (OUTPUT_IS_SRGB ? wear : pow(wear,vec3(2.2)));
		}
		void fragment(){
			vec3 cloth=garment;
			if(finish_style>.5 && finish_style<1.5){
				float tape=1.0-smoothstep(.028,.038,abs(cloth_position.y-1.06));
				vec3 trim=vec3(.84,.79,.56); cloth=mix(cloth,OUTPUT_IS_SRGB ? trim : pow(trim,vec3(2.2)),tape);
			}
			if(finish_style>1.5 && finish_style<2.5){
				float strap=1.0-smoothstep(.025,.036,abs(cloth_position.x+.60*(cloth_position.y-.98)));
				vec3 leather=vec3(.52,.34,.23);
				cloth=mix(cloth,OUTPUT_IS_SRGB ? leather : pow(leather,vec3(2.2)),strap);
				float card=(1.0-smoothstep(.043,.053,abs(cloth_position.x+.123)))*(1.0-smoothstep(.030,.038,abs(cloth_position.y-1.115)));
				vec3 enamel=vec3(.92,.78,.55);
				cloth=mix(cloth,OUTPUT_IS_SRGB ? enamel : pow(enamel,vec3(2.2)),card);
			}
			if(finish_style>2.5){
				vec2 page=cloth_position;
				vec3 folio=mix(vec3(.40,.25,.18),vec3(.64,.41,.25),smoothstep(.53,.58,page.y));
				if(finish_style>3.5){
					vec2 edge=min(page,vec2(1.0)-page);
					float sheet=smoothstep(.045,.085,min(edge.x,edge.y));
					float lines=(1.0-smoothstep(.016,.034,min(abs(page.y-.57),abs(page.y-.36))))*smoothstep(.13,.18,edge.x);
					folio=mix(folio,mix(vec3(.94,.87,.70),vec3(.39,.49,.46),lines),sheet);
				}
				cloth=OUTPUT_IS_SRGB ? folio : pow(folio,vec3(2.2));
			}
			ALBEDO=cloth;ROUGHNESS=.91;
		}"
	material.shader = shader
	return make_parts(pieces)

func pose_color(id: int, action: int, coat: Color, carry := EMPTY_HANDS) -> Color:
	if linear:
		coat = coat.srgb_to_linear()
	# Integers below 2048 survive half-float instance buffers in Compatibility.
	var pack := (carry*16+action)*24
	if carry==TOOL_CASE: pack = 1920+(3 if action==QUEUE else action)*24
	if carry==FIELD_FOLIO:
		# Free action slots between the existing luggage types keep the 24 motion phases.
		var slot := 12
		match action:
			WALK, CLIMB: slot += action
			QUEUE: slot = 15
			REVIEW: slot = 28
		pack = slot*24
	coat.a = float(pack+posmod(id*37,24))/2048.0
	return coat
