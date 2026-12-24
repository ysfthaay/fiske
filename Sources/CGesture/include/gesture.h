#ifndef GESTURE_H
#define GESTURE_H

#include <stdbool.h>
#include <stdint.h>

/* ---- MultitouchSupport veri düzeni (Apple belgelemiyor, topluluk çözdü) ---- */

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position, velocity; } MTVector;

typedef struct {
    int32_t  frame;
    double   timestamp;
    int32_t  pathIndex;
    int32_t  state;        /* 3: yeni dokundu, 4: dokunuyor, diğerleri: havada/kalkıyor */
    int32_t  fingerID;
    int32_t  handID;
    MTVector normalized;   /* 0..1, sol alt köşe (0,0) */
    float    size;
    int32_t  unknown1;
    float    angle, majorAxis, minorAxis;
    MTVector absolute;
    int32_t  unknown2, unknown3;
    float    density;
} MTTouch;

_Static_assert(sizeof(MTTouch) == 96, "MTTouch 96 bayt olmali");

/* ---- Ayarlar ----
 * Bu ikisi menüden değişir: */
void gr_set_swipe_distance(float fraction);  /* trackpad genişliğinin oranı, ilk değer 0.12 */
void gr_set_hold_time(float seconds);        /* seçim için bekletme süresi, ilk değer 0.25 */

/* Bunlar koddan: */

#define GR_SWIPE_RATIO    1.5f   /* bir yöndeki hareket diğerinin en az bu katı olmalı */
#define GR_PAD_ASPECT     0.65f  /* trackpad yükseklik / genişlik */
#define GR_SETTLE_TIME    0.05   /* sn: kaydırma saymadan önce parmak sayısı otursun */
#define GR_TAP_TIME       0.25   /* sn: bundan uzun dokunuş "tap" değildir */
#define GR_TAP_SLOP       0.03f  /* tap ve bekletme sırasında izin verilen kayma */
#define GR_SHOT_GRACE     0.05   /* sn: bir parmak anlık kaybolursa seçimi bitirme */

#define GR_EDGE_SIDE      0.06f  /* sağ/sol şerit, trackpad genişliğinin oranı */
#define GR_EDGE_UPPER     0.09f  /* üst şerit, trackpad yüksekliğinin oranı */
#define GR_EDGE_START     0.08f  /* şeritte bu kadar kayınca ayar başlar */
#define GR_EDGE_STEP_V    0.06f  /* ses / parlaklıkta bir kademe */
#define GR_EDGE_STEP_H    0.08f  /* videoda bir ok tuşu */

typedef enum { GR_EDGE_NONE = 0, GR_EDGE_LEFT, GR_EDGE_RIGHT, GR_EDGE_TOP } gr_edge;

typedef enum {
    GR_NONE = 0,
    GR_SWIPE3_LEFT, GR_SWIPE3_RIGHT, GR_SWIPE3_UP, GR_SWIPE3_DOWN, GR_TAP3,
    GR_SHOT_BEGIN, GR_SHOT_MOVE, GR_SHOT_END, GR_SHOT_CANCEL,
    GR_EDGE_TOUCH,  /* parmak kenar şeridine indi: imleci tut */
    GR_EDGE_HOLD,   /* hâlâ şeritte ya da ayar sürüyor (her karede) */
    GR_EDGE_BEGIN,  /* kaydırma başladı: hangi kenar olduğu belli */
    GR_EDGE_STEP,
    GR_EDGE_END     /* bitti ya da kenar hareketi değilmiş: imleci bırak */
} gr_type;

typedef struct {
    gr_type type;
    float dx, dy;   /* SHOT_* için: parmakların seçim açıldığından beri kayması (y yukarı) */
    gr_edge edge;   /* EDGE_* için: hangi kenar */
    int steps;      /* EDGE_STEP için: + yukarı/sağa, - aşağı/sola */
} gr_event;

typedef struct {
    int     kind;        /* bu harekette görülen en yüksek parmak sayısı */
    bool    done;        /* hareket tetiklendi, parmaklar kalkana kadar bekle */
    bool    shooting;    /* ekran görüntüsü seçimi açık */
    double  start;       /* kind sayısına ulaşılan an */
    double  lost;        /* seçimde 3 parmağın bozulduğu an, 0 = bozulmadı */
    MTPoint origin;
    float   dx, dy;      /* son geçerli kayma */
    float   travel;      /* en büyük kayma */
    bool    fresh;       /* tek parmak kenar şeridine indi, imleç tutuluyor */
    gr_edge edge;        /* etkin kenar */
    float   anchor;      /* son kademenin konumu */
} gr_state;

void     gr_reset(gr_state *s);
gr_event gr_feed(gr_state *s, const MTTouch *touches, int count, double now);

#endif
