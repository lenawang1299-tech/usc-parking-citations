# Builds reports/presentation/usc_parking_slides.pptx: plain white 7-slide deck (slide 6 split over two pages).
# Run: python3 reports/presentation/build_plain_slides.py   (needs python-pptx)
import re
from pptx import Presentation
from pptx.util import Inches, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.oxml.ns import qn
from lxml import etree
import os
HERE=os.path.dirname(os.path.abspath(__file__))
P=os.path.join(HERE,'..','..','outputs','preliminary','figures','')
prs=Presentation(); prs.slide_width=Inches(13.333); prs.slide_height=Inches(7.5)
BL=prs.slide_layouts[6]
def tb(s,x,y,w,h):
    t=s.shapes.add_textbox(Inches(x),Inches(y),Inches(w),Inches(h)).text_frame
    t.word_wrap=True
    for m in ('margin_left','margin_right','margin_top','margin_bottom'): setattr(t,m,0)
    return t
def run(p,text,bold=False,size=20):
    r=p.add_run(); r.text=text; r.font.bold=bold; r.font.size=Pt(size); r.font.name='Arial'; r.font.color.rgb=RGBColor(0,0,0)
def slide(title,items=None,w=12.3,fs=20):
    s=prs.slides.add_slide(BL)
    t=tb(s,0.5,0.35,12.3,0.8); run(t.paragraphs[0],title,True,32)
    if items:
        f=tb(s,0.5,1.3,w,5.8)
        for i,it in enumerate(items):
            lab,txt,lvl=(list(it)+[0])[:3]
            p=f.paragraphs[0] if i==0 else f.add_paragraph()
            pPr=p._p.get_or_add_pPr()
            mar=int(Inches(0.3+0.4*lvl)); pPr.set('marL',str(mar)); pPr.set('indent',str(-int(Inches(0.3))))
            sa=etree.SubElement(pPr,qn('a:spcAft')); etree.SubElement(sa,qn('a:spcPts')).set('val','800')
            bu=etree.SubElement(pPr,qn('a:buChar')); bu.set('char','•' if lvl==0 else '–')
            if lab: run(p,lab+' ',True,fs-2*lvl)
            if txt: run(p,txt,False,fs-2*lvl)
    return s
slide('Introduction',[
 (None,"We're students who drive to USC, and we've paid for parking tickets ourselves."),
 (None,'Each ticket costs money, and it always feels like bad luck.'),
 (None,'So we asked: is it really luck, or does enforcement follow a pattern we can predict?')])
slide('Research question',[
 ('In plain words:','"When should I park so I don\'t get a ticket?"'),
 ('Formally:','"For each main-campus USC parking lot, which hours of a normal school day have the lowest chance of a citation?"'),
 (None,'This is a prediction question, not a causal one. We want a practical guide: "If I park at Royal St., when should I come?"')])
slide('The dataset')
slide('Main variables',[
 ('Outcome:','did the lot get at least one ticket in that hour? (1 = yes, 0 = no)'),
 ('What we predict:','the probability of a ticket in each lot and hour, so a high number means enforcement is likely active then.'),
 ('Predictors:','hour of day (7am to 9pm), day of week, weekday vs weekend, and semester.'),
 ('Sample:','11 main-campus lots, fall and spring class days only (391 days). Event days, summer, breaks, finals and holidays are removed.'),
 ('Caveat:',"this isn't an individual driver's risk, because we don't know how many cars were parked."),
 ('Never used:','plates, account IDs, and appeal outcomes.')],fs=18)
slide('Models we plan to use',[
 ("What we'll try:",'six methods on each lot, and the one that predicts best wins: logit, random forest, lasso logit, pruned classification tree, linear probability model, and a simple baseline (how often that hour had a ticket in the past).'),
 ('How we pick the winner:','train on Fall 2024 to Spring 2026, then test on Fall 2026, data the models have never seen.'),
 ('How sure we are:','bootstrap confidence intervals show whether one hour is really safer than another or just looks that way by chance.'),
 ('What we ruled out, and why:',''),
 ('RD, DiD, IV and RCTs:','these measure cause and effect, like "does a new policy cause more tickets?" We only want to predict when tickets happen, and there\'s no policy change or experiment in our data.',1),
 ('Multinomial logit:','it would tell us which hour a ticket most likely falls in, not the chance of a ticket in each hour, which is what a driver needs.',1),
 ('K-means and PCA:',"they find groups in data but don't predict an outcome, so they can't answer our question.",1)],fs=17)
s6=slide('Preliminary results',[
 ('How we calculated it:','for each lot and hour, we counted the school days with at least one ticket in that hour, then divided by all school days. Weekdays and weekends separately.'),
 ('Example:','Royal St. had 283 weekdays. On 132 of them, at least one ticket was written between 12:00 and 12:59. 132 ÷ 283 = 47%.'),
 ('Royal St. on weekdays:','a ticket at noon on about half of school days (47%), at 9am about 1 in 3 days (35%), at 3pm about 3 in 10 (29%).'),
 ('Downey Way on weekdays:','a ticket at 8am and at noon on more than half of school days (53% and 55%).'),
 ('Weekends and evenings','are much quieter. Royal St. at noon on weekends: only 7% of days.'),
 (None,'These are simple counts from past data, not model predictions yet.')],w=6.8,fs=15)
s6.shapes.add_picture(P+'1_heatmap_lot_hour_weekday_weekend.png',Inches(7.6),Inches(1.3),width=Inches(5.25))
s=slide('Preliminary results (continued)')
s.shapes.add_picture(P+'2_royal_st_hourly_weekday_weekend.png',Inches(0.5),Inches(1.6),width=Inches(6))
s.shapes.add_picture(P+'3_downey_way_hourly_weekday_weekend.png',Inches(6.83),Inches(1.6),width=Inches(6))
slide("What's next",[
 (None,'Fit and compare the six models on every lot.'),
 (None,'Add confidence intervals to separate real safe hours from noise.'),
 (None,'Robustness check with event days kept.'),
 (None,'End product: a simple "parking forecast" for every lot.')])
prs.save(os.path.join(HERE,'usc_parking_slides.pptx'))
