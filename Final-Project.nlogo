globals [
  total-rumors            ; total number of distinct rumor variants that exist
  rumors-believability    ; list storing believability value for each rumor ID
  rumors-ever-3           ; total number of distinct rumor variants with at least 3 believers
  color-mode              ; switches the appearance depending on what the user clicks

]


patches-own [
  credibility             ; how believable this patch is as a sender (0–1)
  believes?               ; whether this patch currently believes a rumor
  rumor-id                ; which rumor variant this patch believes (-1 = none)
  mutation-degree         ; number of times the rumor has mutated in its lineage
  rumors-heard            ; count of distinct rumors this patch has encountered
  heard-rumors-list       ; list of rumor IDs this patch has heard
  current-mutation-chance ; mutation probability when this patch spreads the rumor
  seed?                   ; assigned to origin to show it is the original spreader
]


to setup
  clear-all

  ;; Initialize global rumor information
  set total-rumors 1
  set rumors-believability (list 0.75)
  set rumors-ever-3 (list false)

  ;; Initialize patches
  ask patches [
    ;; Credibility assignment depends on the slider "credibility-distribution"
    if credibility-distribution = 0 [
      ;; uniform 0–1
      set credibility random-float 1
    ]
    if credibility-distribution = 1 [
      ;; high-credibility agents
      set credibility (0.5 + random-float 0.5)
    ]
    if credibility-distribution = 2 [
      ;; low-credibility agents
      set credibility (random-float 0.5)
    ]
    if credibility-distribution = 3 [
      ;; polarized: some very low, some very high
      set credibility ifelse-value (random 2 = 0)
                      [0.2 + random-float 0.1]
                      [0.8 + random-float 0.1]
    ]

    set believes? false
    set rumor-id -1
    set mutation-degree 0
    set rumors-heard 0
    set heard-rumors-list []
    set current-mutation-chance mutation-chance
    set seed? false
  ]

  ;; Seed patch (0,0) with the original rumor
  ask patch 0 0 [
    set credibility 1.0
    set seed? true
    become-believer 0 0 mutation-chance
  ]

  ask patches [ recolor ]

  reset-ticks
end


to go

  ;; Guaranteed first-wave infection from seed during tick 0
  if ticks = 0 [
    ask patches with [seed?] [
      ask neighbors with [not believes?] [
        become-believer 0 0 mutation-chance
      ]
    ]
  ]

  ask patches with [believes?] [
  let receiver one-of neighbors
  ask receiver [
      ;; Every patch that believes a rumor attempts to spread it
      ;; Automatically works if they do not believe a rumor
      ;; If they believe a different rumor, only 10% chance they will consider a new rumor
      if (not believes?) or
      (rumor-id != [rumor-id] of myself and random-float 1 < 0.1)
      [
        consider-rumor
          [credibility] of myself
          [rumor-id] of myself
          [mutation-degree] of myself
          [current-mutation-chance] of myself
      ]
    ]
  ]

  update-believabilities
  update-rumor-ever-3
  tick

end


to consider-rumor [sender-cred rumor-num sender-degree sender-mutation-chance]

  ; If already believes this exact rumor, skip
  if rumor-id = rumor-num [ stop ]

  ; Look up believability of this rumor variant
  let belief item rumor-num rumors-believability

  ; Combines sender credibility (70%) and rumor believability (30%)
  let belief-score (sender-cred * 0.7 + belief * 0.3)

  ; Loosened threshold so spreading is possible at low cred/belief
  if (random-float 1 < belief-score) [

    ; Higher belief-score reduces chance of mutation, but never below 5%
    let reduction (belief-score - 0.4) * 1.2
    if reduction > 0.8 [ set reduction 0.8 ]
    if reduction < 0   [ set reduction 0   ]

    let actual-mutation-chance sender-mutation-chance * (1 - reduction)

    ; MUTATION EVENT
    ifelse (random-float 1 < actual-mutation-chance) [

      mutate-rumor sender-degree belief-score

    ] [
      ; CLEAN TRANSMISSION (no mutation)
      become-believer
        rumor-num
        sender-degree
        (sender-mutation-chance * (1 + (mutation-increase-factor)))
    ]
  ]
end


to mutate-rumor [ old-degree belief-score ]
  let new-id total-rumors               ; new rumor gets the next ID
  set total-rumors total-rumors + 1
  set rumors-ever-3 lput false rumors-ever-3

  ; Believability of the mutated rumor depends on original believability
  let parent-belief belief-score  ;;

  ; Give the mutant a starting believability
  let new-believability parent-belief * 0.75
  if new-believability < 0.1 [ set new-believability 0.1 ]

  set rumors-believability lput new-believability rumors-believability

  ; Mutated rumor becomes slightly more likely to mutate again
  let new-mutation-chance mutation-chance * (1 + (old-degree * 0.1))

  become-believer new-id (old-degree + 1) new-mutation-chance
end


to become-believer [ id degree new-mutation-chance ]
  ; Record the rumor in the patch's memory if first time hearing it
  if not member? id heard-rumors-list [
    set rumors-heard rumors-heard + 1
    set heard-rumors-list lput id heard-rumors-list
  ]

  set believes? true
  set rumor-id id
  set mutation-degree degree
  set current-mutation-chance new-mutation-chance
  recolor
end


to update-believabilities
  let new-values []
  let r 0

  while [ r < total-rumors ] [

    ; Count believers of rumor r
    let believers count patches with [ rumor-id = r ]

    ; Use the rumor’s OWN current believability as a baseline
    let base-belief item r rumors-believability

    let new-val base-belief

    if believers >= 3 [
      ; popular rumors get a bump
      set new-val new-val + (ln (believers + 1)) / 25
    ]

    if believers < 3 [
      ; soften decay so small rumors don't instantly die
      set new-val new-val * 0.97
    ]

    if new-val > 0.95 [ set new-val 0.95 ]
    if new-val < 0.05 [ set new-val 0.05 ]  ; optional floor

    set new-values lput new-val new-values
    set r r + 1
  ]

  set rumors-believability new-values
end


to update-rumor-ever-3
  let r 0
  while [r < total-rumors] [
    let believers count patches with [believes? and rumor-id = r]
    if (believers >= 3) [
      set rumors-ever-3
        replace-item r rumors-ever-3 true
    ]
    set r r + 1
  ]
end


to recolor
  if color-mode = 0 [ recolor-normal stop ]
  if color-mode = 1 [ recolor-by-mutation-degree stop ]
  if color-mode = 3 [ recolor-by-rumors-heard stop ]
  if color-mode = 4 [ recolor-by-credibility stop ]
end


to recolor-normal
  if not believes? [
    set pcolor gray
    stop
  ]

  ;; Original rumor = bright red
  if rumor-id = 0 [
    set pcolor red
    stop
  ]


  let hue item (rumor-id mod length base-colors) base-colors
  set pcolor hue
end


to recolor-by-mutation-degree
  ifelse not believes? [
    set pcolor gray
  ]
   [
    ;; mutation-degree capped for color scaling
    let d mutation-degree
    if d > 6 [ set d 6 ]
    set pcolor scale-color yellow d 0 6
  ]
end


to recolor-by-rumors-heard
  ifelse not believes? [
    set pcolor gray
  ]
  [
    let heard-count rumors-heard
    if heard-count > 8 [ set heard-count 8 ] ;; avoid oversaturation
    set pcolor scale-color blue heard-count 0 8
  ]
end


to recolor-by-credibility
  ;; Gray for non-believers
  ifelse not believes? [
    set pcolor gray
  ]
   [
    let c credibility
    ;; scale credibility (0–1) into a visible green-blue gradient
    set pcolor scale-color green c 0 1
  ]
end


to-report rumor-counts
  let counts []
  let r 0
  while [ r < total-rumors ] [
    let c count patches with [believes? and rumor-id = r]
    set counts lput c counts
    set r r + 1
  ]
  report counts
end


to-report rumors-with-3+
  let count-rumors 0
  let r 0
  while [ r < total-rumors ] [
    if (count patches with [believes? and rumor-id = r]) >= 3 [
      set count-rumors count-rumors + 1
    ]
    set r r + 1
  ]
  report count-rumors
end


to-report rumors-ever-had-3+
  let count-3 0
  let r 0
  while [r < total-rumors] [
    if item r rumors-ever-3 [
      set count-3 count-3 + 1
    ]
    set r r + 1
  ]
  report count-3
end
@#$#@#$#@
GRAPHICS-WINDOW
222
27
577
383
-1
-1
13.9
1
10
1
1
1
0
0
0
1
-12
12
-12
12
1
1
1
ticks
30.0

SLIDER
26
133
198
166
mutation-chance
mutation-chance
0.02
0.14
0.05
0.01
1
NIL
HORIZONTAL

SLIDER
5
185
216
218
mutation-increase-factor
mutation-increase-factor
0
0.05
0.0
0.01
1
NIL
HORIZONTAL

MONITOR
554
536
749
581
Current Unique Rumor Count
length remove-duplicates [rumor-id] of patches with [believes?]
17
1
11

MONITOR
536
472
772
517
% of Population Believing Any Rumor
(count patches with [believes?]) / count patches * 100
17
1
11

MONITOR
289
472
501
517
Agents Believing Original Rumor
count patches with [rumor-id = 0]
17
1
11

BUTTON
32
41
98
74
NIL
setup
NIL
1
T
OBSERVER
NIL
NIL
NIL
NIL
1

BUTTON
119
41
182
74
NIL
go
T
1
T
OBSERVER
NIL
NIL
NIL
NIL
1

MONITOR
475
390
570
435
Total Patches
count patches
17
1
11

BUTTON
74
87
137
120
step
go
NIL
1
T
OBSERVER
NIL
NIL
NIL
NIL
1

PLOT
18
407
261
606
Unique Rumor Count
Time
# of Rumors
0.0
10.0
0.0
10.0
true
false
"" ""
PENS
"default" 1.0 0 -16777216 true "" "plot length remove-duplicates [rumor-id] of patches with [believes?]"

MONITOR
326
533
457
578
Total Rumor Count
total-rumors
17
1
11

MONITOR
287
597
491
642
Total Rumors with 3+ Believers
rumors-with-3+
17
1
11

MONITOR
535
597
768
642
Total Rumors Ever Had 3+ Believers
rumors-ever-had-3+
17
1
11

BUTTON
621
70
732
103
color:normal
set color-mode 0\nask patches [ recolor ]
NIL
1
T
OBSERVER
NIL
NIL
NIL
NIL
1

BUTTON
588
114
757
147
color: mutation depth
set color-mode 1\nask patches [ recolor ]
NIL
1
T
OBSERVER
NIL
NIL
NIL
NIL
1

BUTTON
598
163
757
196
color: rumors heard
set color-mode 3\nask patches [ recolor ]
NIL
1
T
OBSERVER
NIL
NIL
NIL
NIL
1

SLIDER
13
231
207
264
credibility-distribution
credibility-distribution
0
3
3.0
1
1
NIL
HORIZONTAL

BUTTON
588
210
758
243
color: patch credibility
set color-mode 4\nask patches [ recolor ]
NIL
1
T
OBSERVER
NIL
NIL
NIL
NIL
1

TEXTBOX
13
273
163
329
0: Uniform Distribution\n1: High Credibility\n2: Low Credibility\n3: Polarized
11
0.0
1

@#$#@#$#@
## WHAT IS IT?

This program models the spread of a rumor.  The rumor spreads when a person who knows the rumor tells one of their neighbors.  In other words, spatial proximity is a determining factor as to how soon (and perhaps how often) a given individual will hear the rumor.

The neighbors can be defined as either the four adjacent people or the eight adjacent people.  At each time step, every person who knows the rumor randomly chooses a neighbor to tell the rumor to.  The simulation keeps track of who knows the rumor, how many people know the rumor, and how many "repeated tellings" of the rumor occur.

## HOW TO USE IT

EIGHT-MODE? is a switch that determines whether at each time step the rumor spreads to one of four randomly chosen neighbors, or one of eight such neighbors.

As with any rumor, it has to start somewhere, with one or more individuals.  There are three ways to control the start of the rumor:

1. Single source: Press the SETUP-ONE button. This starts the rumor at one point in the center of the world.

2. Random source: Press the SETUP-RANDOM button with the INIT-CLIQUE slider set greater than 0. This "seeds" the rumor randomly by choosing a percentage of the population that knows the rumor initially.  This percentage is set using the INIT-CLIQUE slider.

3. Choose source with mouse: Press either SETUP-ONE or SETUP-RANDOM, then press the SPREAD-RUMOR-WITH-MOUSE button.  While this button is down, clicking the mouse button on a patch in the view will tell the rumor to that patch.

To run the model, you can either "step" through each time step using the STEP button or allow the model to simply run continuously using the GO button.  The model will stop when everyone in the population knows the rumor.

There are three plots:

RUMOR SPREAD - plots the percentage of people who know the rumor at each time step.

SUCCESSIVE DIFFERENCES - plots the number of new people who are hearing the rumor at each time step.

SUCCESSIVE RATIOS - plots the ratio of the number of people who have now heard the rumor compared to the number of people who had heard it before.

The monitor CLIQUE% is the percentage of people that have heard the rumor.

The three coloring buttons to the right of the view give you topographic maps of the world.  The COLOR: WHEN HEARD button colors the patches different shades of YELLOW according to the first time that location heard the rumor.  The COLOR: TIMES HEARD button colors the patches different shades of GREEN according to the number of times that location has heard the rumor.

## THINGS TO NOTICE

The most interesting models to run are those where only a small number of individuals who initially know the rumor.  Use the SPREAD-RUMOR-WITH-MOUSE button to make an initial setup where only three or four patches know the rumor, and all of these patches are in the left half of the world.  Run your model once with "Wrap" off and then again with "Wrap" on.  notice the difference in how the rumor is spread.  Which version seems more realistic to you?

Similarly, run the same model in eight-mode and then in four-mode.  Before you run the model, try to decide, will this make a difference in the spread of the rumor?  Why or why not?

An interesting thing to notice about the spread of the rumor is that the "speed" with which the rumor spreads slows down as more and more people know the rumor.  Why is that? How is that related to the number of "repeated" or "wasted" tellings of the rumor?  How do the two "differences" plot windows help you to understand the dynamics of the rumor spread?

## THINGS TO TRY

Change the shape of the world (by changing the wrap settings in edit World & View) and see how the spread of the rumor changes in a box or a cylinder.

Use SPREAD-RUMOR-WITH-MOUSE to place four "seeds" for the rumor centered in each of the four quadrants of the grid.  Notice the pattern of "repeated tellings."  Move the four "seeds" closer into the center of the grid.  How does the pattern or "repeated tellings" change?  Move the "seeds" away from the center of the grid.  How does the pattern of repeated tellings change?  How will it change if  you turn "wrap" on or off?

Explore other patterns of seeding the rumor and its impact on the pattern of repeated tellings.

## EXTENDING THE MODEL

Here are some suggestions for ways to extend the model.

- Introduce physical barriers into the simulation.  These spatial barriers would be obstacles around which the rumor would have to spread.  One could imagine a room where there was only a one cell entry.  How long would it take to reach the entire population in this case?  And how would that curve (the function of the number of people who know the rumor versus time) compare to the spread of the rumor when there was no such barrier?

- Assign a probability with which the rumor is told.  In the current model, each time a person meets his/her neighbor, s/he tells the neighbor the rumor.  How would the spread of the rumor change if the telling of the rumor took place only 50% of the time? or 30% of the time?

- Currently, person A might keep telling person B the rumor over and over again.  Does the rumor spread differently if no one tells the rumor to someone they've already told or someone who told them?

- Can you make a rumor model that does not spread the rumor through spatial proximity?

## NETLOGO FEATURES

Note the use of the `neighbors` and `neighbors4` primitives to implement 8-mode and 4-mode, respectively.

## RELATED MODELS

Virus, HIV

## CREDITS AND REFERENCES

This model is itself an extension of a physical experiment where spatial proximity was not a factor in the spread of the rumor.  Contact Helen M. Doerr at hmdoerr@syr.edu regarding papers in preparation.  Thanks to Dr. Doerr for inspiration for this model.

## HOW TO CITE

If you mention this model or the NetLogo software in a publication, we ask that you include the citations below.

For the model itself:

* Wilensky, U. (1997).  NetLogo Rumor Mill model.  http://ccl.northwestern.edu/netlogo/models/RumorMill.  Center for Connected Learning and Computer-Based Modeling, Northwestern University, Evanston, IL.

Please cite the NetLogo software as:

* Wilensky, U. (1999). NetLogo. http://ccl.northwestern.edu/netlogo/. Center for Connected Learning and Computer-Based Modeling, Northwestern University, Evanston, IL.

## COPYRIGHT AND LICENSE

Copyright 1997 Uri Wilensky.

![CC BY-NC-SA 3.0](http://ccl.northwestern.edu/images/creativecommons/byncsa.png)

This work is licensed under the Creative Commons Attribution-NonCommercial-ShareAlike 3.0 License.  To view a copy of this license, visit https://creativecommons.org/licenses/by-nc-sa/3.0/ or send a letter to Creative Commons, 559 Nathan Abbott Way, Stanford, California 94305, USA.

Commercial licenses are also available. To inquire about commercial licenses, please contact Uri Wilensky at uri@northwestern.edu.

This model was created as part of the project: CONNECTED MATHEMATICS: MAKING SENSE OF COMPLEX PHENOMENA THROUGH BUILDING OBJECT-BASED PARALLEL MODELS (OBPML).  The project gratefully acknowledges the support of the National Science Foundation (Applications of Advanced Technologies Program) -- grant numbers RED #9552950 and REC #9632612.

This model was converted to NetLogo as part of the projects: PARTICIPATORY SIMULATIONS: NETWORK-BASED DESIGN FOR SYSTEMS LEARNING IN CLASSROOMS and/or INTEGRATED SIMULATION AND MODELING ENVIRONMENT. The project gratefully acknowledges the support of the National Science Foundation (REPP & ROLE programs) -- grant numbers REC #9814682 and REC-0126227. Converted from StarLogoT to NetLogo, 2001.

<!-- 1997 2001 -->
@#$#@#$#@
default
true
0
Polygon -7500403 true true 150 5 40 250 150 205 260 250

airplane
true
0
Polygon -7500403 true true 150 0 135 15 120 60 120 105 15 165 15 195 120 180 135 240 105 270 120 285 150 270 180 285 210 270 165 240 180 180 285 195 285 165 180 105 180 60 165 15

arrow
true
0
Polygon -7500403 true true 150 0 0 150 105 150 105 293 195 293 195 150 300 150

box
false
0
Polygon -7500403 true true 150 285 285 225 285 75 150 135
Polygon -7500403 true true 150 135 15 75 150 15 285 75
Polygon -7500403 true true 15 75 15 225 150 285 150 135
Line -16777216 false 150 285 150 135
Line -16777216 false 150 135 15 75
Line -16777216 false 150 135 285 75

bug
true
0
Circle -7500403 true true 96 182 108
Circle -7500403 true true 110 127 80
Circle -7500403 true true 110 75 80
Line -7500403 true 150 100 80 30
Line -7500403 true 150 100 220 30

butterfly
true
0
Polygon -7500403 true true 150 165 209 199 225 225 225 255 195 270 165 255 150 240
Polygon -7500403 true true 150 165 89 198 75 225 75 255 105 270 135 255 150 240
Polygon -7500403 true true 139 148 100 105 55 90 25 90 10 105 10 135 25 180 40 195 85 194 139 163
Polygon -7500403 true true 162 150 200 105 245 90 275 90 290 105 290 135 275 180 260 195 215 195 162 165
Polygon -16777216 true false 150 255 135 225 120 150 135 120 150 105 165 120 180 150 165 225
Circle -16777216 true false 135 90 30
Line -16777216 false 150 105 195 60
Line -16777216 false 150 105 105 60

car
false
0
Polygon -7500403 true true 300 180 279 164 261 144 240 135 226 132 213 106 203 84 185 63 159 50 135 50 75 60 0 150 0 165 0 225 300 225 300 180
Circle -16777216 true false 180 180 90
Circle -16777216 true false 30 180 90
Polygon -16777216 true false 162 80 132 78 134 135 209 135 194 105 189 96 180 89
Circle -7500403 true true 47 195 58
Circle -7500403 true true 195 195 58

circle
false
0
Circle -7500403 true true 0 0 300

circle 2
false
0
Circle -7500403 true true 0 0 300
Circle -16777216 true false 30 30 240

cow
false
0
Polygon -7500403 true true 200 193 197 249 179 249 177 196 166 187 140 189 93 191 78 179 72 211 49 209 48 181 37 149 25 120 25 89 45 72 103 84 179 75 198 76 252 64 272 81 293 103 285 121 255 121 242 118 224 167
Polygon -7500403 true true 73 210 86 251 62 249 48 208
Polygon -7500403 true true 25 114 16 195 9 204 23 213 25 200 39 123

cylinder
false
0
Circle -7500403 true true 0 0 300

dot
false
0
Circle -7500403 true true 90 90 120

face happy
false
0
Circle -7500403 true true 8 8 285
Circle -16777216 true false 60 75 60
Circle -16777216 true false 180 75 60
Polygon -16777216 true false 150 255 90 239 62 213 47 191 67 179 90 203 109 218 150 225 192 218 210 203 227 181 251 194 236 217 212 240

face neutral
false
0
Circle -7500403 true true 8 7 285
Circle -16777216 true false 60 75 60
Circle -16777216 true false 180 75 60
Rectangle -16777216 true false 60 195 240 225

face sad
false
0
Circle -7500403 true true 8 8 285
Circle -16777216 true false 60 75 60
Circle -16777216 true false 180 75 60
Polygon -16777216 true false 150 168 90 184 62 210 47 232 67 244 90 220 109 205 150 198 192 205 210 220 227 242 251 229 236 206 212 183

fish
false
0
Polygon -1 true false 44 131 21 87 15 86 0 120 15 150 0 180 13 214 20 212 45 166
Polygon -1 true false 135 195 119 235 95 218 76 210 46 204 60 165
Polygon -1 true false 75 45 83 77 71 103 86 114 166 78 135 60
Polygon -7500403 true true 30 136 151 77 226 81 280 119 292 146 292 160 287 170 270 195 195 210 151 212 30 166
Circle -16777216 true false 215 106 30

flag
false
0
Rectangle -7500403 true true 60 15 75 300
Polygon -7500403 true true 90 150 270 90 90 30
Line -7500403 true 75 135 90 135
Line -7500403 true 75 45 90 45

flower
false
0
Polygon -10899396 true false 135 120 165 165 180 210 180 240 150 300 165 300 195 240 195 195 165 135
Circle -7500403 true true 85 132 38
Circle -7500403 true true 130 147 38
Circle -7500403 true true 192 85 38
Circle -7500403 true true 85 40 38
Circle -7500403 true true 177 40 38
Circle -7500403 true true 177 132 38
Circle -7500403 true true 70 85 38
Circle -7500403 true true 130 25 38
Circle -7500403 true true 96 51 108
Circle -16777216 true false 113 68 74
Polygon -10899396 true false 189 233 219 188 249 173 279 188 234 218
Polygon -10899396 true false 180 255 150 210 105 210 75 240 135 240

house
false
0
Rectangle -7500403 true true 45 120 255 285
Rectangle -16777216 true false 120 210 180 285
Polygon -7500403 true true 15 120 150 15 285 120
Line -16777216 false 30 120 270 120

leaf
false
0
Polygon -7500403 true true 150 210 135 195 120 210 60 210 30 195 60 180 60 165 15 135 30 120 15 105 40 104 45 90 60 90 90 105 105 120 120 120 105 60 120 60 135 30 150 15 165 30 180 60 195 60 180 120 195 120 210 105 240 90 255 90 263 104 285 105 270 120 285 135 240 165 240 180 270 195 240 210 180 210 165 195
Polygon -7500403 true true 135 195 135 240 120 255 105 255 105 285 135 285 165 240 165 195

line
true
0
Line -7500403 true 150 0 150 300

line half
true
0
Line -7500403 true 150 0 150 150

pentagon
false
0
Polygon -7500403 true true 150 15 15 120 60 285 240 285 285 120

person
false
0
Circle -7500403 true true 110 5 80
Polygon -7500403 true true 105 90 120 195 90 285 105 300 135 300 150 225 165 300 195 300 210 285 180 195 195 90
Rectangle -7500403 true true 127 79 172 94
Polygon -7500403 true true 195 90 240 150 225 180 165 105
Polygon -7500403 true true 105 90 60 150 75 180 135 105

plant
false
0
Rectangle -7500403 true true 135 90 165 300
Polygon -7500403 true true 135 255 90 210 45 195 75 255 135 285
Polygon -7500403 true true 165 255 210 210 255 195 225 255 165 285
Polygon -7500403 true true 135 180 90 135 45 120 75 180 135 210
Polygon -7500403 true true 165 180 165 210 225 180 255 120 210 135
Polygon -7500403 true true 135 105 90 60 45 45 75 105 135 135
Polygon -7500403 true true 165 105 165 135 225 105 255 45 210 60
Polygon -7500403 true true 135 90 120 45 150 15 180 45 165 90

square
false
0
Rectangle -7500403 true true 30 30 270 270

square 2
false
0
Rectangle -7500403 true true 30 30 270 270
Rectangle -16777216 true false 60 60 240 240

star
false
0
Polygon -7500403 true true 151 1 185 108 298 108 207 175 242 282 151 216 59 282 94 175 3 108 116 108

target
false
0
Circle -7500403 true true 0 0 300
Circle -16777216 true false 30 30 240
Circle -7500403 true true 60 60 180
Circle -16777216 true false 90 90 120
Circle -7500403 true true 120 120 60

tree
false
0
Circle -7500403 true true 118 3 94
Rectangle -6459832 true false 120 195 180 300
Circle -7500403 true true 65 21 108
Circle -7500403 true true 116 41 127
Circle -7500403 true true 45 90 120
Circle -7500403 true true 104 74 152

triangle
false
0
Polygon -7500403 true true 150 30 15 255 285 255

triangle 2
false
0
Polygon -7500403 true true 150 30 15 255 285 255
Polygon -16777216 true false 151 99 225 223 75 224

truck
false
0
Rectangle -7500403 true true 4 45 195 187
Polygon -7500403 true true 296 193 296 150 259 134 244 104 208 104 207 194
Rectangle -1 true false 195 60 195 105
Polygon -16777216 true false 238 112 252 141 219 141 218 112
Circle -16777216 true false 234 174 42
Rectangle -7500403 true true 181 185 214 194
Circle -16777216 true false 144 174 42
Circle -16777216 true false 24 174 42
Circle -7500403 false true 24 174 42
Circle -7500403 false true 144 174 42
Circle -7500403 false true 234 174 42

turtle
true
0
Polygon -10899396 true false 215 204 240 233 246 254 228 266 215 252 193 210
Polygon -10899396 true false 195 90 225 75 245 75 260 89 269 108 261 124 240 105 225 105 210 105
Polygon -10899396 true false 105 90 75 75 55 75 40 89 31 108 39 124 60 105 75 105 90 105
Polygon -10899396 true false 132 85 134 64 107 51 108 17 150 2 192 18 192 52 169 65 172 87
Polygon -10899396 true false 85 204 60 233 54 254 72 266 85 252 107 210
Polygon -7500403 true true 119 75 179 75 209 101 224 135 220 225 175 261 128 261 81 224 74 135 88 99

wheel
false
0
Circle -7500403 true true 3 3 294
Circle -16777216 true false 30 30 240
Line -7500403 true 150 285 150 15
Line -7500403 true 15 150 285 150
Circle -7500403 true true 120 120 60
Line -7500403 true 216 40 79 269
Line -7500403 true 40 84 269 221
Line -7500403 true 40 216 269 79
Line -7500403 true 84 40 221 269

x
false
0
Polygon -7500403 true true 270 75 225 30 30 225 75 270
Polygon -7500403 true true 30 75 75 30 270 225 225 270
@#$#@#$#@
NetLogo 6.4.0
@#$#@#$#@
setup true
repeat 90 [ go ]
@#$#@#$#@
@#$#@#$#@
<experiments>
  <experiment name="RumorSpreadExperiment" repetitions="1" runMetricsEveryStep="true">
    <setup>setup</setup>
    <go>go</go>
    <metric>ticks</metric>
    <metric>count patches with [believes?]</metric>
    <metric>count patches with [believes? and rumor-id = 0]</metric>
    <metric>length remove-duplicates [rumor-id] of patches with [believes?]</metric>
    <metric>mean [mutation-degree] of patches with [believes?]</metric>
    <metric>count patches with [believes? and mutation-degree &gt; 0]</metric>
    <metric>total-rumors</metric>
    <enumeratedValueSet variable="tick-limit">
      <value value="1000"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="initial-believability">
      <value value="0.4"/>
      <value value="0.5"/>
      <value value="0.6"/>
      <value value="0.7"/>
      <value value="0.8"/>
      <value value="0.9"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="mutation-increase-factor">
      <value value="0"/>
      <value value="0.02"/>
      <value value="0.04"/>
      <value value="0.06"/>
      <value value="0.08"/>
      <value value="1"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="mutation-chance">
      <value value="0.1"/>
      <value value="0.15"/>
      <value value="0.2"/>
      <value value="0.25"/>
      <value value="0.3"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="eight-mode?">
      <value value="true"/>
    </enumeratedValueSet>
  </experiment>
  <experiment name="CopyRumorSpreadExperiment" repetitions="1" runMetricsEveryStep="true">
    <setup>setup</setup>
    <go>go</go>
    <metric>ticks</metric>
    <metric>count patches with [believes?]</metric>
    <metric>count patches with [believes? and rumor-id = 0]</metric>
    <metric>length remove-duplicates [rumor-id] of patches with [believes?]</metric>
    <metric>mean [mutation-degree] of patches with [believes?]</metric>
    <metric>count patches with [believes? and mutation-degree &gt; 0]</metric>
    <metric>total-rumors</metric>
    <enumeratedValueSet variable="tick-limit">
      <value value="500"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="initial-believability">
      <value value="0.4"/>
      <value value="0.5"/>
      <value value="0.6"/>
      <value value="0.7"/>
      <value value="0.8"/>
      <value value="0.9"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="mutation-increase-factor">
      <value value="0"/>
      <value value="0.02"/>
      <value value="0.04"/>
      <value value="0.06"/>
      <value value="0.08"/>
      <value value="1"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="mutation-chance">
      <value value="0.1"/>
      <value value="0.15"/>
      <value value="0.2"/>
      <value value="0.25"/>
      <value value="0.3"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="eight-mode?">
      <value value="true"/>
    </enumeratedValueSet>
  </experiment>
  <experiment name="LowMutateRumorSpreadExperiment (copy)" repetitions="1" runMetricsEveryStep="true">
    <setup>setup</setup>
    <go>go</go>
    <exitCondition>ticks &gt;= 300</exitCondition>
    <metric>ticks</metric>
    <metric>count patches with [believes?]</metric>
    <metric>count patches with [believes? and rumor-id = 0]</metric>
    <metric>length remove-duplicates [rumor-id] of patches with [believes?]</metric>
    <metric>mean [mutation-degree] of patches with [believes?]</metric>
    <metric>count patches with [believes? and mutation-degree &gt; 0]</metric>
    <metric>total-rumors</metric>
    <enumeratedValueSet variable="initial-believability">
      <value value="0.4"/>
      <value value="0.5"/>
      <value value="0.6"/>
      <value value="0.7"/>
      <value value="0.8"/>
      <value value="0.9"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="mutation-increase-factor">
      <value value="0"/>
      <value value="0.02"/>
      <value value="0.04"/>
      <value value="0.06"/>
      <value value="0.08"/>
      <value value="0.1"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="mutation-chance">
      <value value="0.01"/>
      <value value="0.05"/>
      <value value="0.1"/>
      <value value="0.15"/>
      <value value="0.2"/>
      <value value="0.25"/>
    </enumeratedValueSet>
  </experiment>
  <experiment name="UpdatedRumorSpreadExperiment" repetitions="5" runMetricsEveryStep="true">
    <setup>setup</setup>
    <go>go</go>
    <exitCondition>ticks &gt;= 300</exitCondition>
    <metric>ticks</metric>
    <metric>count patches with [believes? and rumor-id = 0]</metric>
    <metric>length remove-duplicates [rumor-id] of patches with [believes?]</metric>
    <metric>count patches with [believes? and mutation-degree &gt; 0]</metric>
    <metric>total-rumors</metric>
    <metric>rumors-with-3+</metric>
    <metric>rumors-ever-had-3+</metric>
    <enumeratedValueSet variable="initial-believability">
      <value value="0.75"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="mutation-increase-factor">
      <value value="0"/>
      <value value="0.01"/>
      <value value="0.02"/>
      <value value="0.03"/>
      <value value="0.04"/>
      <value value="0.05"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="mutation-chance">
      <value value="0.04"/>
      <value value="0.08"/>
      <value value="0.12"/>
      <value value="0.16"/>
      <value value="0.2"/>
      <value value="0.24"/>
    </enumeratedValueSet>
  </experiment>
  <experiment name="RumorSpreadFinalLong" repetitions="10" runMetricsEveryStep="true">
    <setup>setup</setup>
    <go>go</go>
    <exitCondition>ticks &gt;= 300</exitCondition>
    <metric>ticks</metric>
    <metric>count patches with [believes? and rumor-id = 0]</metric>
    <metric>length remove-duplicates [rumor-id] of patches with [believes?]</metric>
    <metric>count patches with [believes? and mutation-degree &gt; 0]</metric>
    <metric>ifelse-value (any? patches with [believes?]) [mean [mutation-degree] of patches with [believes?]] [0]</metric>
    <metric>max [mutation-degree] of patches</metric>
    <metric>total-rumors</metric>
    <metric>rumors-with-3+</metric>
    <metric>rumors-ever-had-3+</metric>
    <metric>rumors-believability</metric>
    <metric>ifelse-value (any? patches with [believes?]) [mean [credibility] of patches with [believes?]] [0]</metric>
    <metric>ifelse-value (any? patches with [mutation-degree &gt; 0]) [mean [credibility] of patches with [mutation-degree &gt; 0]] [0]</metric>
    <enumeratedValueSet variable="mutation-chance">
      <value value="0.02"/>
      <value value="0.04"/>
      <value value="0.06"/>
      <value value="0.08"/>
      <value value="0.1"/>
      <value value="0.12"/>
      <value value="0.14"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="mutation-increase-factor">
      <value value="0"/>
      <value value="0.01"/>
      <value value="0.02"/>
      <value value="0.03"/>
      <value value="0.04"/>
      <value value="0.05"/>
    </enumeratedValueSet>
    <enumeratedValueSet variable="credibility-distribution">
      <value value="0"/>
      <value value="1"/>
      <value value="2"/>
      <value value="3"/>
    </enumeratedValueSet>
  </experiment>
</experiments>
@#$#@#$#@
@#$#@#$#@
default
0.0
-0.2 0 0.0 1.0
0.0 1 1.0 0.0
0.2 0 0.0 1.0
link direction
true
0
Line -7500403 true 150 150 90 180
Line -7500403 true 150 150 210 180
@#$#@#$#@
0
@#$#@#$#@
