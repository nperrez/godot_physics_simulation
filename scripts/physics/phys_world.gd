class_name PhysWorld
extends RefCounted

var bodies: Array[PhysBody]
const gravity = Vector2(0, 981)
var bottom_y: float
var debug_manifolds: Array[Manifold]

func step(dt) -> void:
	debug_manifolds.clear();
	for body in bodies:
		if !body.is_static:
			if body.position.y > bottom_y:
				bodies.erase(body);
			body.linear_velocity += gravity * dt;
			body.position += body.linear_velocity * dt;
			body.rotation += body.angular_velocity * dt;
			body.update_shape();
			
	for i in range(bodies.size()):
		for j in range(i + 1, bodies.size()):
			var a = bodies[i];
			var b = bodies[j];
			if a.is_static && b.is_static:
				continue;
			if !a.aabb.intersects(b.aabb):
				continue;
			var m = Collisions.detect(a, b);
			if m == null:
				continue;
			_separate(m);
			Collisions.find_contacts(m);
			_resolve(m);
			debug_manifolds.append(m);

func _separate(m: Manifold) -> void:
	var a = m.body_a;
	var b = m.body_b;
	var total_inv_mass = a.inv_mass + b.inv_mass;
	if total_inv_mass == 0:		#both bodies static
		return
	a.position -= m.normal * m.depth * (a.inv_mass / total_inv_mass);
	b.position += m.normal * m.depth * (b.inv_mass / total_inv_mass);
	a.update_shape();
	b.update_shape();

func _resolve(m: Manifold) -> void:
	var a := m.body_a;
	var b := m.body_b;
	var n := m.normal;
	var count := m.contacts.size();
	var e := minf(a.restitution, b.restitution);
	
	var js := PackedFloat32Array();
	var ras := PackedVector2Array();
	var rbs := PackedVector2Array();
	
	for c: Vector2 in m.contacts:
		var ra := c - a.position;
		var rb := c - b.position;
		ras.append(ra);
		rbs.append(rb);

		var va := a.linear_velocity + cross_sv(a.angular_velocity, ra);
		var vb := b.linear_velocity + cross_sv(b.angular_velocity, rb);
		var vn := (vb - va).dot(n);
		if vn > 0.0:
			js.append(0.0);
			continue;

		var ra_n := ra.cross(n);
		var rb_n := rb.cross(n);
		var denom := a.inv_mass + b.inv_mass + ra_n * ra_n * a.inv_inertia + rb_n * rb_n * b.inv_inertia;
		js.append(-(1.0 + e) * vn / denom / count);
		
	for i in count:
		var impulse := n * js[i];
		a.linear_velocity -= impulse * a.inv_mass;
		a.angular_velocity -= ras[i].cross(impulse) * a.inv_inertia;
		b.linear_velocity += impulse * b.inv_mass;
		b.angular_velocity += rbs[i].cross(impulse) * b.inv_inertia;
		
		
	var mu := sqrt(a.friction * b.friction);
	
	var jts := PackedFloat32Array();
	var ts := PackedVector2Array();
	
	for i in count:
		var ra := ras[i];
		var rb := rbs[i];
		var va := a.linear_velocity + cross_sv(a.angular_velocity, ra);
		var vb := b.linear_velocity + cross_sv(b.angular_velocity, rb);
		var v_rel := vb - va;
		
		var t := v_rel - n * v_rel.dot(n);
		if t.is_zero_approx():
			jts.append(0.0);
			ts.append(Vector2.ZERO);
			continue;
		t = t.normalized();
		
		var ra_t := ra.cross(t);
		var rb_t := rb.cross(t);
		var denom := a.inv_mass + b.inv_mass + ra_t * ra_t * a.inv_inertia + rb_t * rb_t * b.inv_inertia;
		var jt := -v_rel.dot(t) / denom / count;
		jt = clampf(jt, -js[i] * mu, js[i] * mu);
		jts.append(jt);
		ts.append(t);
		
	for i in count:
		var impulse := ts[i] * jts[i];
		a.linear_velocity -= impulse * a.inv_mass;
		a.angular_velocity -= ras[i].cross(impulse) * a.inv_inertia;
		b.linear_velocity += impulse * b.inv_mass;
		b.angular_velocity += rbs[i].cross(impulse) * b.inv_inertia;

static func cross_sv(w: float, r: Vector2) -> Vector2:
	return Vector2(-w * r.y, w * r.x);
