/* cc -I Sources/CGesture/include Sources/CGesture/gesture.c Tests/gesture_test.c -lm -o /tmp/t && /tmp/t */
#include "gesture.h"

#include <stdio.h>
#include <string.h>

static gr_state S;
static double T = 100;
static int seen[24], failures, total_steps;
static gr_edge last_edge;
static gr_event last_end;

static void feed(int n, float x, float y) {
    MTTouch t[8];
    memset(t, 0, sizeof t);
    for (int i = 0; i < n; i++) {
        t[i].state = 4;
        t[i].normalized.position = (MTPoint){ x + 0.08f * i, y };
    }
    T += 0.008;   /* ~125 Hz */
    gr_event e = gr_feed(&S, t, n, T);
    seen[e.type]++;
    if (e.type == GR_SHOT_END) last_end = e;
    if (e.type == GR_EDGE_STEP) { total_steps += e.steps; last_edge = e.edge; }
}
static void hold(int n, float x, float y, int frames) { while (frames--) feed(n, x, y); }
static void drag(int n, float dx, float dy, int frames) {
    for (int i = 0; i <= frames; i++) feed(n, 0.4f + dx * i / frames, 0.4f + dy * i / frames);
}
static void slide(float x0, float y0, float x1, float y1) {
    for (int i = 0; i <= 60; i++) feed(1, x0 + (x1 - x0) * i / 60, y0 + (y1 - y0) * i / 60);
}
static void check_edge(const char *name, gr_edge edge, int steps) {
    /* Her tutulan imleç bırakılmalı; yoksa imleç donuk kalır. */
    bool ok = seen[GR_EDGE_BEGIN] == (edge != 0) && seen[GR_EDGE_TOUCH] == seen[GR_EDGE_END]
           && last_edge == edge && total_steps == steps;
    if (!ok) failures++;
    printf("%s  %s (%d kademe)\n", ok ? "ok  " : "HATA", name, total_steps);
}
static void begin(void) { gr_reset(&S); total_steps = 0; last_edge = GR_EDGE_NONE; memset(seen, 0, sizeof seen); }

static void check(const char *name, int total, gr_type a, int na) {
    int sum = 0;
    for (int i = 1; i < 24; i++) if (i != GR_SHOT_MOVE) sum += seen[i];
    bool ok = sum == total && seen[a] == na;
    if (!ok) failures++;
    printf("%s  %s\n", ok ? "ok  " : "HATA", name);
}

int main(void) {
    begin(); drag(3, .3f, 0, 30); hold(0, 0, 0, 1);  check("3 parmak saga: tek tetik", 1, GR_SWIPE3_RIGHT, 1);
    begin(); drag(3, -.3f, 0, 30); hold(0, 0, 0, 1); check("3 parmak sola", 1, GR_SWIPE3_LEFT, 1);
    begin(); drag(3, .02f, .5f, 30); hold(0, 0, 0, 1); check("3 parmak yukari: geri ac", 1, GR_SWIPE3_UP, 1);
    begin(); drag(4, 0, .5f, 30); hold(0, 0, 0, 1); check("4 parmak yukari Mission Control'e kalir", 0, GR_NONE, seen[0]);
    begin(); drag(3, .02f, -.35f, 30); hold(0, 0, 0, 1); check("3 parmak asagi: kucult", 1, GR_SWIPE3_DOWN, 1);
    begin(); drag(3, .3f, -.1f, 30); hold(0, 0, 0, 1); check("hafif asagi egimli saga: yine saga", 1, GR_SWIPE3_RIGHT, 1);
    begin(); hold(3, .4f, .4f, 40); drag(3, 0, -.35f, 30); hold(0, 0, 0, 1); check("secimde asagi cekmek kucultmez", 2, GR_SHOT_END, 1);
    begin(); drag(4, 0, -.35f, 30); hold(0, 0, 0, 1); check("4 parmak asagi: hicbir sey", 0, GR_NONE, seen[0]);
    begin(); hold(3, .4f, .4f, 12); hold(0, 0, 0, 1); check("3 parmak tap", 1, GR_TAP3, 1);
    begin(); hold(1, .4f, .4f, 2); hold(2, .4f, .4f, 2); hold(3, .4f, .4f, 8); hold(2, .4f, .4f, 1); hold(1, .4f, .4f, 1); hold(0, 0, 0, 1);
    check("tap: parmaklar tek tek inip kalkar", 1, GR_TAP3, 1);
    begin(); drag(2, .4f, 0, 30); hold(0, 0, 0, 1);  check("2 parmak scroll: hicbir sey", 0, GR_NONE, seen[0]);
    begin(); drag(1, .4f, 0, 30); hold(0, 0, 0, 1);  check("1 parmak imlec: hicbir sey", 0, GR_NONE, seen[0]);

    begin(); hold(3, .4f, .4f, 40); drag(3, .3f, -.2f, 40); hold(2, .9f, .1f, 1); hold(0, 0, 0, 1);
    check("beklet + kaydir: secim ac + bitir", 2, GR_SHOT_END, 1);
    bool exact = last_end.dx > .299f && last_end.dx < .301f && last_end.dy < -.199f && last_end.dy > -.201f;
    if (!exact) failures++;
    printf("%s  parmak kalkarken secim kaymiyor (%.3f, %.3f)\n", exact ? "ok  " : "HATA", last_end.dx, last_end.dy);

    begin(); hold(3, .4f, .4f, 40); hold(2, .5f, .4f, 2); hold(3, .5f, .4f, 5); hold(0, 0, 0, 1);
    check("secimde parmak anlik kaybolur: bolunmez", 2, GR_SHOT_END, 1);
    begin(); hold(3, .4f, .4f, 40); hold(2, .4f, .4f, 60); hold(0, 0, 0, 1);
    check("3'ten 2'ye inip bekle: bir kez biter", 2, GR_SHOT_END, 1);
    begin(); hold(3, .4f, .4f, 40); hold(4, .4f, .4f, 60); hold(0, 0, 0, 1);
    check("secimde 4. parmak iptal eder", 2, GR_SHOT_CANCEL, 1);
    begin(); drag(3, .1f, 0, 60); hold(3, .5f, .4f, 60); hold(0, 0, 0, 1);
    check("yarim kalan kaydirma secim acmaz", 0, GR_NONE, seen[0]);

    begin(); hold(3, .4f, .4f, 4); drag(4, -.4f, 0, 60); hold(3, .1f, .4f, 60); hold(0, 0, 0, 1);
    check("4 parmak kaydirma macOS'e kalir", 0, GR_NONE, seen[0]);
    begin(); hold(4, .4f, .4f, 80); hold(0, 0, 0, 1); check("4 parmak bekletme: hicbir sey", 0, GR_NONE, seen[0]);
    begin(); drag(5, .3f, 0, 30); hold(0, 0, 0, 1); check("5 parmak: hicbir sey", 0, GR_NONE, seen[0]);

    gr_set_swipe_distance(.18f);
    begin(); drag(3, .15f, 0, 30); hold(0, 0, 0, 1); check("dusuk hassasiyet: kisa kaydirma sayilmaz", 0, GR_NONE, seen[0]);
    gr_set_swipe_distance(.08f);
    begin(); drag(3, .1f, 0, 20); hold(0, 0, 0, 1); check("yuksek hassasiyet: kisa kaydirma sayilir", 1, GR_SWIPE3_RIGHT, 1);
    gr_set_swipe_distance(.12f);
    gr_set_hold_time(.4f);
    begin(); hold(3, .4f, .4f, 40); hold(0, 0, 0, 1); check("uzun bekletme ayari: 0.32 sn secim acmaz", 0, GR_NONE, seen[0]);
    gr_set_hold_time(.25f);

    begin(); drag(3, .3f, 0, 30); hold(0, 0, 0, 1); drag(3, -.3f, 0, 30); hold(0, 0, 0, 1);
    check("arka arkaya iki kaydirma", 2, GR_SWIPE3_LEFT, 1);

    begin(); slide(.97f, .2f, .97f, .8f); hold(0, 0, 0, 1); check_edge("sag kenar yukari: parlaklik artar", GR_EDGE_RIGHT, 8);
    begin(); slide(.03f, .8f, .03f, .2f); hold(0, 0, 0, 1); check_edge("sol kenar asagi: ses azalir", GR_EDGE_LEFT, -8);
    begin(); slide(.2f, .96f, .8f, .96f); hold(0, 0, 0, 1); check_edge("ust kenar saga: ileri sar", GR_EDGE_TOP, 6);
    begin(); slide(.97f, .2f, .97f, .6f); slide(.97f, .6f, .97f, .2f); hold(0, 0, 0, 1);
    check_edge("kaldirmadan geri donus", GR_EDGE_RIGHT, -1);
    begin(); slide(.5f, .2f, .5f, .8f); hold(0, 0, 0, 1); check_edge("ortada imlec: hicbir sey", GR_EDGE_NONE, 0);
    begin(); slide(.97f, .5f, .3f, .6f); hold(0, 0, 0, 1); check_edge("kenardan iceri imlec: hicbir sey", GR_EDGE_NONE, 0);
    begin(); slide(.5f, .5f, .97f, .5f); slide(.97f, .5f, .97f, .1f); hold(0, 0, 0, 1);
    check_edge("ortadan kenara gelen imlec: hicbir sey", GR_EDGE_NONE, 0);
    begin(); hold(1, .97f, .3f, 2); drag(2, 0, .4f, 30); hold(1, .97f, .3f, 1); slide(.97f, .3f, .97f, .9f); hold(0, 0, 0, 1);
    check_edge("scroll'dan kalan parmak: hicbir sey", GR_EDGE_NONE, 0);
    begin(); slide(.97f, .2f, .97f, .5f); hold(2, .5f, .5f, 5); hold(0, 0, 0, 1);
    check_edge("ikinci parmak ayari bitirir", GR_EDGE_RIGHT, 3);
    begin(); hold(3, .4f, .4f, 10); hold(1, .4f, .4f, 10); hold(3, .4f, .4f, 10); hold(0, 0, 0, 1);
    check("bir parmak dururken iki tap", 2, GR_TAP3, 2);

    begin(); hold(1, .97f, .5f, 10); hold(0, 0, 0, 1); check_edge("kenara dokunup kaldirma: imlec birakilir", GR_EDGE_NONE, 0);
    begin(); slide(.97f, .5f, .5f, .5f);
    bool freed = seen[GR_EDGE_TOUCH] == 1 && seen[GR_EDGE_END] == 1;
    if (!freed) failures++;
    printf("%s  iceri kayinca imlec parmak kalkmadan birakilir\n", freed ? "ok  " : "HATA");

    printf(failures ? "\n%d test basarisiz\n" : "\nHepsi gecti\n", failures);
    return failures != 0;
}
