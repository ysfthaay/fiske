#include "gesture.h"

#include <math.h>
#include <stdatomic.h>
#include <string.h>

/* Menü ana iş parçacığında yazar, trackpad kendi iş parçacığında okur. */
static _Atomic float swipe_distance = 0.12f;
static _Atomic float hold_time = 0.25f;

void gr_set_swipe_distance(float fraction) { swipe_distance = fraction; }
void gr_set_hold_time(float seconds) { hold_time = seconds; }

void gr_reset(gr_state *s) { memset(s, 0, sizeof *s); }

static gr_event event(gr_type type, const gr_state *s) {
    return (gr_event){ type, s->dx, s->dy, s->edge, 0 };
}

/* Trackpad'e gerçekten değen parmakları say, ağırlık merkezlerini bul. */
static int centroid(const MTTouch *touches, int count, MTPoint *out) {
    int n = 0;
    float x = 0, y = 0;
    for (int i = 0; i < count; i++) {
        if (touches[i].state != 3 && touches[i].state != 4) continue;
        x += touches[i].normalized.position.x;
        y += touches[i].normalized.position.y;
        n++;
    }
    if (n) *out = (MTPoint){ x / n, y / n };
    return n;
}

/* Tek parmak kenar şeridinde kalarak yeterince kaydıysa hangi kenar olduğunu söyler. */
static gr_edge edge_started(const gr_state *s, MTPoint c) {
    float ax = fabsf(s->dx), ay = fabsf(s->dy);
    if (ay >= GR_EDGE_START && ay * GR_PAD_ASPECT > 2 * ax) {
        if (s->origin.x <= GR_EDGE_SIDE && c.x <= 1.5f * GR_EDGE_SIDE) return GR_EDGE_LEFT;
        if (s->origin.x >= 1 - GR_EDGE_SIDE && c.x >= 1 - 1.5f * GR_EDGE_SIDE) return GR_EDGE_RIGHT;
    }
    if (ax >= GR_EDGE_START && ax > 2 * ay * GR_PAD_ASPECT
        && s->origin.y >= 1 - GR_EDGE_UPPER && c.y >= 1 - 1.5f * GR_EDGE_UPPER) return GR_EDGE_TOP;
    return GR_EDGE_NONE;
}

static bool in_strip(MTPoint p, float scale) {
    return p.x <= scale * GR_EDGE_SIDE || p.x >= 1 - scale * GR_EDGE_SIDE
        || p.y >= 1 - scale * GR_EDGE_UPPER;
}

gr_event gr_feed(gr_state *s, const MTTouch *touches, int count, double now) {
    MTPoint c = { 0, 0 };
    int n = centroid(touches, count, &c);

    /* Yeni parmak eklendi: ölçümü yeni sayıyla baştan başlat. */
    if (n > s->kind && !s->done) {
        /* Seçim açıkken 4. parmak iptal eder; kenarda ikinci parmak ayarı bitirir. */
        gr_event stop = event(s->shooting ? GR_SHOT_CANCEL : s->fresh ? GR_EDGE_END : GR_NONE, s);
        s->fresh = s->kind == 0 && n == 1 && in_strip(c, 1);
        s->edge = GR_EDGE_NONE;
        s->kind = n;
        s->start = now;
        s->origin = c;
        s->dx = s->dy = s->travel = 0;
        s->shooting = false;
        s->lost = 0;
        return s->fresh ? event(GR_EDGE_TOUCH, s) : stop;
    }

    /* Merkez yalnızca bütün parmaklar yerindeyken anlamlı; biri kalkınca zıplar. */
    if (n == s->kind && n > 0) {
        s->dx = c.x - s->origin.x;
        s->dy = c.y - s->origin.y;
        s->travel = fmaxf(s->travel, hypotf(s->dx, s->dy * GR_PAD_ASPECT));
    }

    gr_event out = event(GR_NONE, s);
    double held = now - s->start;

    if (s->shooting) {
        if (n == 3) {
            s->lost = 0;
            out = event(GR_SHOT_MOVE, s);
        } else {
            if (s->lost == 0) s->lost = now;
            if (n <= 1 || now - s->lost > GR_SHOT_GRACE) {
                s->shooting = false;
                s->done = true;
                out = event(GR_SHOT_END, s);
            }
        }
    } else if (!s->done && s->kind == 3) {   /* 4 ve 5 parmak macOS'in */
        if (n == 3) {
            float across = fabsf(s->dx), along = fabsf(s->dy) * GR_PAD_ASPECT;
            if (held >= GR_SETTLE_TIME && along >= swipe_distance && along >= GR_SWIPE_RATIO * across) {
                s->done = true;
                out = event(s->dy > 0 ? GR_SWIPE3_UP : GR_SWIPE3_DOWN, s);
            } else if (held >= GR_SETTLE_TIME && across >= swipe_distance
                       && across >= GR_SWIPE_RATIO * along) {
                s->done = true;
                out = event(s->dx > 0 ? GR_SWIPE3_RIGHT : GR_SWIPE3_LEFT, s);
            } else if (held >= hold_time && s->travel <= GR_TAP_SLOP) {
                /* Kıpırdamadan bekledi: seçim buradan başlasın. */
                s->shooting = true;
                s->origin = c;
                s->dx = s->dy = 0;
                out = event(GR_SHOT_BEGIN, s);
            }
        } else {
            s->done = true;
            if (held <= GR_TAP_TIME && s->travel <= GR_TAP_SLOP) out = event(GR_TAP3, s);
        }
    }

    if (s->kind == 1) {
        if (n == 0) {
            if (s->fresh) out = event(GR_EDGE_END, s);
        } else if (s->edge) {
            bool top = s->edge == GR_EDGE_TOP;
            float step = top ? GR_EDGE_STEP_H : GR_EDGE_STEP_V;
            out = event(GR_EDGE_HOLD, s);
            int steps = (int)(((top ? c.x : c.y) - s->anchor) / step);
            if (steps) {
                s->anchor += steps * step;
                out = event(GR_EDGE_STEP, s);
                out.steps = steps;
            }
        } else if (s->fresh) {
            out = event(GR_EDGE_HOLD, s);
            if (!in_strip(c, 1.5f)) {   /* içeri kaydı: normal imleç */
                s->fresh = false;
                out = event(GR_EDGE_END, s);
            } else if ((s->edge = edge_started(s, c))) {
                s->anchor = s->edge == GR_EDGE_TOP ? c.x : c.y;
                out = event(GR_EDGE_BEGIN, s);
            }
        }
    }

    /* Parmaklar kalktı: sıradaki harekete hazır ol. */
    if (n == 0) {
        gr_reset(s);
    } else if (n == 1 && s->kind > 1) {
        gr_reset(s);
        s->kind = 1;   /* geride kalan parmak kenar hareketi sayılmaz (fresh = false) */
        s->start = now;
        s->origin = c;
    }
    return out;
}
