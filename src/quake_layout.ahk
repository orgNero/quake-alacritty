#Requires AutoHotkey v2.0
; -------------------------------------------------------------
; Quake Layout - pure tiling geometry
; -------------------------------------------------------------
; This file is a shipped, pure module (DEC-10). It defines functions and
; local constants only: no OS, GUI, file, environment or timer calls, and no
; mutation of shared state. Every input arrives in the arguments; the only
; output is a fresh object holding pane and divider rectangles.
;
; QuakeComputeLayout is the single source of pane and divider rectangles for
; the tiler. Its arithmetic reproduces the pre-extraction TileAlacritty
; behaviour exactly. The golden vectors below are literal, hand-transcribed
; expectations; they are never produced by calling QuakeComputeLayout.

; Returns a caller-supplied option, or a default when it is absent.
QLayoutOpt(opts, name, default)
{
    if (IsObject(opts) && opts.HasProp(name))
        return opts.%name%
    return default
}

; Computes pane and divider rectangles for a work area.
; workArea: {left, top, right, bottom} in physical pixels.
; opts:     {gap, visorHeightPercent, tileLayout, twoPaneLayout, singlePaneSide}.
; Returns:  {panes: Array<{x, y, w, h}>, dividers: Array<{x, y, w, h}>}.
QuakeComputeLayout(workArea, paneCount, opts := "")
{
    left   := workArea.left
    top    := workArea.top
    right  := workArea.right
    bottom := workArea.bottom

    totalWidth  := right - left
    totalHeight := bottom - top

    gapSetting    := QLayoutOpt(opts, "gap", 0)
    visorPercent  := QLayoutOpt(opts, "visorHeightPercent", 0.40)
    tileLayout    := QLayoutOpt(opts, "tileLayout", "bottom")
    twoPaneLayout := QLayoutOpt(opts, "twoPaneLayout", "side-by-side-visor")
    singlePaneSide := QLayoutOpt(opts, "singlePaneSide", "")

    ; One pane never leaves a seam.
    gap := (paneCount > 1) ? gapSetting : 0

    panes := []
    dividers := []

    if (paneCount <= 0)
        return {panes: panes, dividers: dividers}

    ; ---------------------------------------------------------
    ; Case 1: exactly one pane
    ; ---------------------------------------------------------
    if (paneCount == 1)
    {
        if (singlePaneSide == "left")
        {
            thisW := Floor((totalWidth - gap) / 2)
            panes.Push({x: left, y: top, w: thisW, h: totalHeight})
        }
        else if (singlePaneSide == "right")
        {
            thisW := Floor((totalWidth - gap) / 2)
            currentX := left + totalWidth - thisW
            panes.Push({x: currentX, y: top, w: thisW, h: totalHeight})
        }
        else
        {
            topHeight := Floor(totalHeight * visorPercent)
            panes.Push({x: left, y: top, w: totalWidth, h: topHeight})
        }
        return {panes: panes, dividers: dividers}
    }

    ; ---------------------------------------------------------
    ; Case 2: exactly two panes
    ; ---------------------------------------------------------
    if (paneCount == 2)
    {
        if (twoPaneLayout == "top-bottom" || twoPaneLayout == "horizontal-full" || twoPaneLayout == "horizontal")
        {
            availHeight := totalHeight - gap
            h1 := Floor(availHeight / 2)
            h2 := availHeight - h1

            panes.Push({x: left, y: top, w: totalWidth, h: h1})
            if (gap > 0)
                dividers.Push({x: left, y: top + h1, w: totalWidth, h: gap})
            panes.Push({x: left, y: top + h1 + gap, w: totalWidth, h: h2})
        }
        else if (twoPaneLayout == "left-stacked")
        {
            colW := Floor((totalWidth - gap) / 2)
            availHeight := totalHeight - gap
            h1 := Floor(availHeight / 2)
            h2 := availHeight - h1

            panes.Push({x: left, y: top, w: colW, h: h1})
            if (gap > 0)
                dividers.Push({x: left, y: top + h1, w: colW, h: gap})
            panes.Push({x: left, y: top + h1 + gap, w: colW, h: h2})
        }
        else if (twoPaneLayout == "right-stacked")
        {
            colW := Floor((totalWidth - gap) / 2)
            leftX := left + totalWidth - colW
            availHeight := totalHeight - gap
            h1 := Floor(availHeight / 2)
            h2 := availHeight - h1

            panes.Push({x: leftX, y: top, w: colW, h: h1})
            if (gap > 0)
                dividers.Push({x: leftX, y: top + h1, w: colW, h: gap})
            panes.Push({x: leftX, y: top + h1 + gap, w: colW, h: h2})
        }
        else
        {
            paneHeight := (twoPaneLayout == "side-by-side-full") ? totalHeight : Floor(totalHeight * visorPercent)
            availWidth := totalWidth - gap
            col1W := Floor(availWidth / 2)
            col2W := availWidth - col1W

            panes.Push({x: left, y: top, w: col1W, h: paneHeight})
            if (gap > 0)
                dividers.Push({x: left + col1W, y: top, w: gap, h: paneHeight})
            panes.Push({x: left + col1W + gap, y: top, w: col2W, h: paneHeight})
        }
        return {panes: panes, dividers: dividers}
    }

    ; ---------------------------------------------------------
    ; Case 3: exactly three panes (four cardinal orientations)
    ; ---------------------------------------------------------
    if (paneCount == 3)
    {
        if (tileLayout == "top")
        {
            availHeight := totalHeight - gap
            topHeight   := Floor(availHeight / 2)
            botHeight   := availHeight - topHeight
            botY        := top + topHeight + gap

            availWidth  := totalWidth - gap
            bot1W       := Floor(availWidth / 2)
            bot2W       := availWidth - bot1W

            panes.Push({x: left, y: top, w: totalWidth, h: topHeight})
            if (gap > 0)
                dividers.Push({x: left, y: top + topHeight, w: totalWidth, h: gap})
            panes.Push({x: left, y: botY, w: bot1W, h: botHeight})
            if (gap > 0)
                dividers.Push({x: left + bot1W, y: botY, w: gap, h: botHeight})
            panes.Push({x: left + bot1W + gap, y: botY, w: bot2W, h: botHeight})
        }
        else if (tileLayout == "left")
        {
            availWidth  := totalWidth - gap
            masterWidth := Floor(availWidth / 2)
            rightWidth  := availWidth - masterWidth
            rightX      := left + masterWidth + gap

            availHeight := totalHeight - gap
            h1          := Floor(availHeight / 2)
            h2          := availHeight - h1

            panes.Push({x: left, y: top, w: masterWidth, h: totalHeight})
            if (gap > 0)
                dividers.Push({x: left + masterWidth, y: top, w: gap, h: totalHeight})
            panes.Push({x: rightX, y: top, w: rightWidth, h: h1})
            if (gap > 0)
                dividers.Push({x: rightX, y: top + h1, w: rightWidth, h: gap})
            panes.Push({x: rightX, y: top + h1 + gap, w: rightWidth, h: h2})
        }
        else if (tileLayout == "right")
        {
            availWidth  := totalWidth - gap
            leftWidth   := Floor(availWidth / 2)
            masterWidth := availWidth - leftWidth
            rightX      := left + leftWidth + gap

            availHeight := totalHeight - gap
            h1          := Floor(availHeight / 2)
            h2          := availHeight - h1

            panes.Push({x: left, y: top, w: leftWidth, h: h1})
            panes.Push({x: rightX, y: top, w: masterWidth, h: totalHeight})
            panes.Push({x: left, y: top + h1 + gap, w: leftWidth, h: h2})
            if (gap > 0)
                dividers.Push({x: left, y: top + h1, w: leftWidth, h: gap})
            if (gap > 0)
                dividers.Push({x: left + leftWidth, y: top, w: gap, h: totalHeight})
        }
        else ; "bottom" (default)
        {
            availHeight := totalHeight - gap
            topHeight   := Floor(availHeight / 2)
            botHeight   := availHeight - topHeight
            botY        := top + topHeight + gap

            availWidth  := totalWidth - gap
            top1W       := Floor(availWidth / 2)
            top2W       := availWidth - top1W

            panes.Push({x: left, y: top, w: top1W, h: topHeight})
            if (gap > 0)
                dividers.Push({x: left + top1W, y: top, w: gap, h: topHeight})
            panes.Push({x: left + top1W + gap, y: top, w: top2W, h: topHeight})
            if (gap > 0)
                dividers.Push({x: left, y: top + topHeight, w: totalWidth, h: gap})
            panes.Push({x: left, y: botY, w: totalWidth, h: botHeight})
        }
        return {panes: panes, dividers: dividers}
    }

    ; ---------------------------------------------------------
    ; Case 4: four or more panes (two-row distribution)
    ; ---------------------------------------------------------
    topCount := Ceil(paneCount / 2)
    botCount := paneCount - topCount

    availHeight := totalHeight - gap
    topHeight   := Floor(availHeight / 2)
    botHeight   := availHeight - topHeight
    botY        := top + topHeight + gap

    topAvailWidth   := totalWidth - ((topCount - 1) * gap)
    baseTopColWidth := Floor(topAvailWidth / topCount)
    currentX := left
    Loop topCount {
        idx := A_Index
        thisW := (idx == topCount) ? (left + totalWidth - currentX) : baseTopColWidth
        panes.Push({x: currentX, y: top, w: thisW, h: topHeight})
        currentX += thisW

        if (idx < topCount && gap > 0)
        {
            dividers.Push({x: currentX, y: top, w: gap, h: topHeight})
            currentX += gap
        }
    }

    if (botCount > 0)
    {
        if (gap > 0)
            dividers.Push({x: left, y: top + topHeight, w: totalWidth, h: gap})

        botAvailWidth   := totalWidth - ((botCount - 1) * gap)
        baseBotColWidth := Floor(botAvailWidth / botCount)
        currentX := left
        Loop botCount {
            idx := A_Index
            thisW := (idx == botCount) ? (left + totalWidth - currentX) : baseBotColWidth
            panes.Push({x: currentX, y: botY, w: thisW, h: botHeight})
            currentX += thisW

            if (idx < botCount && gap > 0)
            {
                dividers.Push({x: currentX, y: botY, w: gap, h: botHeight})
                currentX += gap
            }
        }
    }

    return {panes: panes, dividers: dividers}
}

; Compares one vector's literal expectation with a computed layout.
; Returns "" on a match, or a short description of the first mismatch.
QGeometryMismatch(vec, actual)
{
    if (actual.panes.Length != vec.panes.Length)
        return "pane count " . actual.panes.Length . " != " . vec.panes.Length

    for i, expected in vec.panes
    {
        got := actual.panes[i]
        if (got.x != expected.x || got.y != expected.y || got.w != expected.w || got.h != expected.h)
            return "pane " . i . " (" . got.x . "," . got.y . "," . got.w . "," . got.h . ") != (" . expected.x . "," . expected.y . "," . expected.w . "," . expected.h . ")"
    }

    if (actual.dividers.Length != vec.dividers.Length)
        return "divider count " . actual.dividers.Length . " != " . vec.dividers.Length

    for i, expected in vec.dividers
    {
        got := actual.dividers[i]
        if (got.x != expected.x || got.y != expected.y || got.w != expected.w || got.h != expected.h)
            return "divider " . i . " (" . got.x . "," . got.y . "," . got.w . "," . got.h . ") != (" . expected.x . "," . expected.y . "," . expected.w . "," . expected.h . ")"
    }

    return ""
}

; Literal golden vectors. Canonical work area is {0,0,1920,1040} with gap 2
; and visorHeightPercent 0.40 unless a case states otherwise.
QuakeGeometryVectors()
{
    return [
        ; ---- the 13 fixed cases -------------------------------------------
        {
            name: "1 visor",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 1,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 1920, h: 416}
            ],
            dividers: []
        },
        {
            name: "1 left",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 1,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: "left"},
            panes: [
                {x: 0, y: 0, w: 960, h: 1040}
            ],
            dividers: []
        },
        {
            name: "1 right",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 1,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: "right"},
            panes: [
                {x: 960, y: 0, w: 960, h: 1040}
            ],
            dividers: []
        },
        {
            name: "2 side-by-side-visor",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 959, h: 416},
                {x: 961, y: 0, w: 959, h: 416}
            ],
            dividers: [
                {x: 959, y: 0, w: 2, h: 416}
            ]
        },
        {
            name: "2 side-by-side-full",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-full", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 959, h: 1040},
                {x: 961, y: 0, w: 959, h: 1040}
            ],
            dividers: [
                {x: 959, y: 0, w: 2, h: 1040}
            ]
        },
        {
            name: "2 top-bottom",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "top-bottom", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 1920, h: 519},
                {x: 0, y: 521, w: 1920, h: 519}
            ],
            dividers: [
                {x: 0, y: 519, w: 1920, h: 2}
            ]
        },
        {
            name: "2 left-stacked",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "left-stacked", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 959, h: 519},
                {x: 0, y: 521, w: 959, h: 519}
            ],
            dividers: [
                {x: 0, y: 519, w: 959, h: 2}
            ]
        },
        {
            name: "2 right-stacked",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "right-stacked", singlePaneSide: ""},
            panes: [
                {x: 961, y: 0, w: 959, h: 519},
                {x: 961, y: 521, w: 959, h: 519}
            ],
            dividers: [
                {x: 961, y: 519, w: 959, h: 2}
            ]
        },
        {
            name: "3 top",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 3,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "top", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 1920, h: 519},
                {x: 0, y: 521, w: 959, h: 519},
                {x: 961, y: 521, w: 959, h: 519}
            ],
            dividers: [
                {x: 0, y: 519, w: 1920, h: 2},
                {x: 959, y: 521, w: 2, h: 519}
            ]
        },
        {
            name: "3 bottom",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 3,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 959, h: 519},
                {x: 961, y: 0, w: 959, h: 519},
                {x: 0, y: 521, w: 1920, h: 519}
            ],
            dividers: [
                {x: 959, y: 0, w: 2, h: 519},
                {x: 0, y: 519, w: 1920, h: 2}
            ]
        },
        {
            name: "3 left",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 3,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "left", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 959, h: 1040},
                {x: 961, y: 0, w: 959, h: 519},
                {x: 961, y: 521, w: 959, h: 519}
            ],
            dividers: [
                {x: 959, y: 0, w: 2, h: 1040},
                {x: 961, y: 519, w: 959, h: 2}
            ]
        },
        {
            name: "3 right",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 3,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "right", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 959, h: 519},
                {x: 961, y: 0, w: 959, h: 1040},
                {x: 0, y: 521, w: 959, h: 519}
            ],
            dividers: [
                {x: 0, y: 519, w: 959, h: 2},
                {x: 959, y: 0, w: 2, h: 1040}
            ]
        },
        {
            name: "4 quad",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 4,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 959, h: 519},
                {x: 961, y: 0, w: 959, h: 519},
                {x: 0, y: 521, w: 959, h: 519},
                {x: 961, y: 521, w: 959, h: 519}
            ],
            dividers: [
                {x: 959, y: 0, w: 2, h: 519},
                {x: 0, y: 519, w: 1920, h: 2},
                {x: 959, y: 521, w: 2, h: 519}
            ]
        },

        ; ---- five panes and the gap / taskbar / scaling cases -------------
        {
            name: "5 panes",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 5,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 638, h: 519},
                {x: 640, y: 0, w: 638, h: 519},
                {x: 1280, y: 0, w: 640, h: 519},
                {x: 0, y: 521, w: 959, h: 519},
                {x: 961, y: 521, w: 959, h: 519}
            ],
            dividers: [
                {x: 638, y: 0, w: 2, h: 519},
                {x: 1278, y: 0, w: 2, h: 519},
                {x: 0, y: 519, w: 1920, h: 2},
                {x: 959, y: 521, w: 2, h: 519}
            ]
        },
        {
            name: "2 side-by-side-full gap 0",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 0, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-full", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 960, h: 1040},
                {x: 960, y: 0, w: 960, h: 1040}
            ],
            dividers: []
        },
        {
            name: "3 bottom gap 0",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 3,
            opts: {gap: 0, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 960, h: 520},
                {x: 960, y: 0, w: 960, h: 520},
                {x: 0, y: 520, w: 1920, h: 520}
            ],
            dividers: []
        },
        {
            name: "4 quad gap 0",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 4,
            opts: {gap: 0, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 960, h: 520},
                {x: 960, y: 0, w: 960, h: 520},
                {x: 0, y: 520, w: 960, h: 520},
                {x: 960, y: 520, w: 960, h: 520}
            ],
            dividers: []
        },
        {
            name: "2 side-by-side-full gap 10",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 10, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-full", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 955, h: 1040},
                {x: 965, y: 0, w: 955, h: 1040}
            ],
            dividers: [
                {x: 955, y: 0, w: 10, h: 1040}
            ]
        },
        {
            name: "2 side-by-side-full negative origin",
            workArea: {left: -1920, top: 0, right: 0, bottom: 1040},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-full", singlePaneSide: ""},
            panes: [
                {x: -1920, y: 0, w: 959, h: 1040},
                {x: -959, y: 0, w: 959, h: 1040}
            ],
            dividers: [
                {x: -961, y: 0, w: 2, h: 1040}
            ]
        },
        {
            name: "2 side-by-side-visor left taskbar",
            workArea: {left: 60, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 60, y: 0, w: 929, h: 416},
                {x: 991, y: 0, w: 929, h: 416}
            ],
            dividers: [
                {x: 989, y: 0, w: 2, h: 416}
            ]
        },
        {
            name: "2 top-bottom top taskbar",
            workArea: {left: 0, top: 40, right: 1920, bottom: 1080},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "top-bottom", singlePaneSide: ""},
            panes: [
                {x: 0, y: 40, w: 1920, h: 519},
                {x: 0, y: 561, w: 1920, h: 519}
            ],
            dividers: [
                {x: 0, y: 559, w: 1920, h: 2}
            ]
        },
        {
            name: "2 side-by-side-visor 125 percent",
            workArea: {left: 0, top: 0, right: 1536, bottom: 832},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 767, h: 332},
                {x: 769, y: 0, w: 767, h: 332}
            ],
            dividers: [
                {x: 767, y: 0, w: 2, h: 332}
            ]
        },
        {
            name: "2 side-by-side-visor 150 percent",
            workArea: {left: 0, top: 0, right: 1280, bottom: 690},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 639, h: 276},
                {x: 641, y: 0, w: 639, h: 276}
            ],
            dividers: [
                {x: 639, y: 0, w: 2, h: 276}
            ]
        },

        ; ---- six, seven and eight panes -----------------------------------
        {
            name: "6 panes",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 6,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 638, h: 519},
                {x: 640, y: 0, w: 638, h: 519},
                {x: 1280, y: 0, w: 640, h: 519},
                {x: 0, y: 521, w: 638, h: 519},
                {x: 640, y: 521, w: 638, h: 519},
                {x: 1280, y: 521, w: 640, h: 519}
            ],
            dividers: [
                {x: 638, y: 0, w: 2, h: 519},
                {x: 1278, y: 0, w: 2, h: 519},
                {x: 0, y: 519, w: 1920, h: 2},
                {x: 638, y: 521, w: 2, h: 519},
                {x: 1278, y: 521, w: 2, h: 519}
            ]
        },
        {
            name: "7 panes",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 7,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 478, h: 519},
                {x: 480, y: 0, w: 478, h: 519},
                {x: 960, y: 0, w: 478, h: 519},
                {x: 1440, y: 0, w: 480, h: 519},
                {x: 0, y: 521, w: 638, h: 519},
                {x: 640, y: 521, w: 638, h: 519},
                {x: 1280, y: 521, w: 640, h: 519}
            ],
            dividers: [
                {x: 478, y: 0, w: 2, h: 519},
                {x: 958, y: 0, w: 2, h: 519},
                {x: 1438, y: 0, w: 2, h: 519},
                {x: 0, y: 519, w: 1920, h: 2},
                {x: 638, y: 521, w: 2, h: 519},
                {x: 1278, y: 521, w: 2, h: 519}
            ]
        },
        {
            name: "8 panes",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 8,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 478, h: 519},
                {x: 480, y: 0, w: 478, h: 519},
                {x: 960, y: 0, w: 478, h: 519},
                {x: 1440, y: 0, w: 480, h: 519},
                {x: 0, y: 521, w: 478, h: 519},
                {x: 480, y: 521, w: 478, h: 519},
                {x: 960, y: 521, w: 478, h: 519},
                {x: 1440, y: 521, w: 480, h: 519}
            ],
            dividers: [
                {x: 478, y: 0, w: 2, h: 519},
                {x: 958, y: 0, w: 2, h: 519},
                {x: 1438, y: 0, w: 2, h: 519},
                {x: 0, y: 519, w: 1920, h: 2},
                {x: 478, y: 521, w: 2, h: 519},
                {x: 958, y: 521, w: 2, h: 519},
                {x: 1438, y: 521, w: 2, h: 519}
            ]
        },

        ; ---- additional fixed cases ---------------------------------------
        {
            name: "1 visor 50 percent",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 1,
            opts: {gap: 2, visorHeightPercent: 0.50, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 1920, h: 520}
            ],
            dividers: []
        },
        {
            name: "1 left odd width",
            workArea: {left: 0, top: 0, right: 1921, bottom: 1040},
            paneCount: 1,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: "left"},
            panes: [
                {x: 0, y: 0, w: 960, h: 1040}
            ],
            dividers: []
        },
        {
            name: "2 side-by-side-visor odd width",
            workArea: {left: 0, top: 0, right: 1921, bottom: 1040},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 959, h: 416},
                {x: 961, y: 0, w: 960, h: 416}
            ],
            dividers: [
                {x: 959, y: 0, w: 2, h: 416}
            ]
        },
        {
            name: "2 side-by-side-visor right taskbar",
            workArea: {left: 0, top: 0, right: 1860, bottom: 1040},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 929, h: 416},
                {x: 931, y: 0, w: 929, h: 416}
            ],
            dividers: [
                {x: 929, y: 0, w: 2, h: 416}
            ]
        },
        {
            name: "2 top-bottom bottom taskbar",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1000},
            paneCount: 2,
            opts: {gap: 2, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "top-bottom", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 1920, h: 499},
                {x: 0, y: 501, w: 1920, h: 499}
            ],
            dividers: [
                {x: 0, y: 499, w: 1920, h: 2}
            ]
        },

        ; ---- extra gap-0 parity cases -------------------------------------
        {
            name: "2 side-by-side-visor gap 0",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 0, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 960, h: 416},
                {x: 960, y: 0, w: 960, h: 416}
            ],
            dividers: []
        },
        {
            name: "3 top gap 0",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 3,
            opts: {gap: 0, visorHeightPercent: 0.40, tileLayout: "top", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 1920, h: 520},
                {x: 0, y: 520, w: 960, h: 520},
                {x: 960, y: 520, w: 960, h: 520}
            ],
            dividers: []
        },
        {
            name: "2 top-bottom gap 0",
            workArea: {left: 0, top: 0, right: 1920, bottom: 1040},
            paneCount: 2,
            opts: {gap: 0, visorHeightPercent: 0.40, tileLayout: "bottom", twoPaneLayout: "top-bottom", singlePaneSide: ""},
            panes: [
                {x: 0, y: 0, w: 1920, h: 520},
                {x: 0, y: 520, w: 1920, h: 520}
            ],
            dividers: []
        }
    ]
}

; Runs every golden vector through the engine.
; Returns {cases, failures, firstFailure}; firstFailure is "" on a clean run.
QuakeGeometrySelfTest()
{
    vectors := QuakeGeometryVectors()
    failures := 0
    firstFailure := ""

    for vec in vectors
    {
        actual := QuakeComputeLayout(vec.workArea, vec.paneCount, vec.opts)
        mismatch := QGeometryMismatch(vec, actual)
        if (mismatch != "")
        {
            failures += 1
            if (firstFailure == "")
                firstFailure := vec.name . ": " . mismatch
        }
    }

    return {cases: vectors.Length, failures: failures, firstFailure: firstFailure}
}

; -------------------------------------------------------------
; Pane-count transitions (one table for spawn, close and watchdog)
; -------------------------------------------------------------
; The layout modes 1 <-> 2 <-> 3 are the same rules everywhere: a visor that
; splits keeps its stacking side, a 3-pane layout remembers which two-pane
; layout it came from, and 4+ panes keep the modes they had. Pane *order* is
; the caller's business; this function returns modes only.

; Returns a new state for a pane-count change. The input object is never
; mutated. state: {tileLayout, twoPaneLayout, singlePaneSide}.
QuakeTransitionState(state, oldCount, newCount)
{
    out := {
        tileLayout: state.tileLayout,
        twoPaneLayout: state.twoPaneLayout,
        singlePaneSide: state.singlePaneSide
    }

    if (newCount == 2 && oldCount == 1)
    {
        ; Visor -> split: a side-docked visor becomes a stack on that side.
        if (state.singlePaneSide == "left")
        {
            out.twoPaneLayout := "left-stacked"
            out.singlePaneSide := ""
        }
        else if (state.singlePaneSide == "right")
        {
            out.twoPaneLayout := "right-stacked"
            out.singlePaneSide := ""
        }
    }
    else if (newCount == 3 && oldCount == 2)
    {
        ; Two panes -> three: orient the master opposite the stack.
        if (state.twoPaneLayout == "left-stacked")
            out.tileLayout := "right"
        else if (state.twoPaneLayout == "right-stacked")
            out.tileLayout := "left"
        else if (state.twoPaneLayout == "top-bottom")
            out.tileLayout := "top"
    }
    else if (newCount == 1 && oldCount == 2)
    {
        ; Two panes -> visor: remember the side the stack collapsed from.
        if (state.twoPaneLayout == "left-stacked")
            out.singlePaneSide := "left"
        else if (state.twoPaneLayout == "right-stacked")
            out.singlePaneSide := "right"
        else
            out.singlePaneSide := ""
    }
    else if (newCount == 2 && oldCount == 3)
    {
        ; Three panes -> two: turn the master back into a stack.
        if (state.tileLayout == "right")
            out.twoPaneLayout := "left-stacked"
        else if (state.tileLayout == "left")
            out.twoPaneLayout := "right-stacked"
        else if (state.tileLayout == "top" || state.tileLayout == "bottom")
            out.twoPaneLayout := "top-bottom"
    }

    return out
}

; Compares one transition vector's literal expectation with the result.
; before is a snapshot of the input state, used to prove non-mutation.
; Returns "" on a match, or a short description of the first mismatch.
QTransitionMismatch(vec, actual, before)
{
    if (actual.tileLayout != vec.expected.tileLayout)
        return "tileLayout " . actual.tileLayout . " != " . vec.expected.tileLayout
    if (actual.twoPaneLayout != vec.expected.twoPaneLayout)
        return "twoPaneLayout " . actual.twoPaneLayout . " != " . vec.expected.twoPaneLayout
    if (actual.singlePaneSide != vec.expected.singlePaneSide)
        return "singlePaneSide " . actual.singlePaneSide . " != " . vec.expected.singlePaneSide
    if (vec.state.tileLayout != before.tileLayout
        || vec.state.twoPaneLayout != before.twoPaneLayout
        || vec.state.singlePaneSide != before.singlePaneSide)
        return "input state was mutated"
    return ""
}

; Literal transition vectors: one per branch of every rule, plus the
; unchanged cases (1->1, 2->2, 3->3, 4->3, 3->4). Expectations are written
; out by hand and are never produced by calling QuakeTransitionState.
QuakeTransitionVectors()
{
    return [
        ; ---- 1 -> 2: a side-docked visor becomes a stack on that side ------
        {
            name: "1->2 from left",
            state: {tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: "left"},
            oldCount: 1, newCount: 2,
            expected: {tileLayout: "bottom", twoPaneLayout: "left-stacked", singlePaneSide: ""}
        },
        {
            name: "1->2 from right",
            state: {tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: "right"},
            oldCount: 1, newCount: 2,
            expected: {tileLayout: "bottom", twoPaneLayout: "right-stacked", singlePaneSide: ""}
        },
        {
            name: "1->2 from visor",
            state: {tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            oldCount: 1, newCount: 2,
            expected: {tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""}
        },

        ; ---- 2 -> 3: orient the master opposite the stack -----------------
        {
            name: "2->3 from left-stacked",
            state: {tileLayout: "left", twoPaneLayout: "left-stacked", singlePaneSide: ""},
            oldCount: 2, newCount: 3,
            expected: {tileLayout: "right", twoPaneLayout: "left-stacked", singlePaneSide: ""}
        },
        {
            name: "2->3 from right-stacked",
            state: {tileLayout: "bottom", twoPaneLayout: "right-stacked", singlePaneSide: ""},
            oldCount: 2, newCount: 3,
            expected: {tileLayout: "left", twoPaneLayout: "right-stacked", singlePaneSide: ""}
        },
        {
            name: "2->3 from top-bottom",
            state: {tileLayout: "left", twoPaneLayout: "top-bottom", singlePaneSide: ""},
            oldCount: 2, newCount: 3,
            expected: {tileLayout: "top", twoPaneLayout: "top-bottom", singlePaneSide: ""}
        },
        {
            name: "2->3 from visor",
            state: {tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            oldCount: 2, newCount: 3,
            expected: {tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""}
        },
        {
            name: "2->3 from left-stacked already right",
            state: {tileLayout: "right", twoPaneLayout: "left-stacked", singlePaneSide: ""},
            oldCount: 2, newCount: 3,
            expected: {tileLayout: "right", twoPaneLayout: "left-stacked", singlePaneSide: ""}
        },

        ; ---- 2 -> 1: remember the side the stack collapsed from -----------
        {
            name: "2->1 from left-stacked",
            state: {tileLayout: "bottom", twoPaneLayout: "left-stacked", singlePaneSide: ""},
            oldCount: 2, newCount: 1,
            expected: {tileLayout: "bottom", twoPaneLayout: "left-stacked", singlePaneSide: "left"}
        },
        {
            name: "2->1 from right-stacked",
            state: {tileLayout: "bottom", twoPaneLayout: "right-stacked", singlePaneSide: ""},
            oldCount: 2, newCount: 1,
            expected: {tileLayout: "bottom", twoPaneLayout: "right-stacked", singlePaneSide: "right"}
        },
        {
            name: "2->1 from top-bottom",
            state: {tileLayout: "bottom", twoPaneLayout: "top-bottom", singlePaneSide: "left"},
            oldCount: 2, newCount: 1,
            expected: {tileLayout: "bottom", twoPaneLayout: "top-bottom", singlePaneSide: ""}
        },

        ; ---- 3 -> 2: turn the master back into a stack --------------------
        {
            name: "3->2 from right",
            state: {tileLayout: "right", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            oldCount: 3, newCount: 2,
            expected: {tileLayout: "right", twoPaneLayout: "left-stacked", singlePaneSide: ""}
        },
        {
            name: "3->2 from left",
            state: {tileLayout: "left", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            oldCount: 3, newCount: 2,
            expected: {tileLayout: "left", twoPaneLayout: "right-stacked", singlePaneSide: ""}
        },
        {
            name: "3->2 from top",
            state: {tileLayout: "top", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            oldCount: 3, newCount: 2,
            expected: {tileLayout: "top", twoPaneLayout: "top-bottom", singlePaneSide: ""}
        },
        {
            name: "3->2 from bottom",
            state: {tileLayout: "bottom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            oldCount: 3, newCount: 2,
            expected: {tileLayout: "bottom", twoPaneLayout: "top-bottom", singlePaneSide: ""}
        },
        {
            name: "3->2 from an unknown tile layout",
            state: {tileLayout: "custom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""},
            oldCount: 3, newCount: 2,
            expected: {tileLayout: "custom", twoPaneLayout: "side-by-side-visor", singlePaneSide: ""}
        },

        ; ---- counts the table must leave alone ----------------------------
        {
            name: "1->1 unchanged",
            state: {tileLayout: "left", twoPaneLayout: "top-bottom", singlePaneSide: "right"},
            oldCount: 1, newCount: 1,
            expected: {tileLayout: "left", twoPaneLayout: "top-bottom", singlePaneSide: "right"}
        },
        {
            name: "2->2 unchanged",
            state: {tileLayout: "right", twoPaneLayout: "left-stacked", singlePaneSide: "left"},
            oldCount: 2, newCount: 2,
            expected: {tileLayout: "right", twoPaneLayout: "left-stacked", singlePaneSide: "left"}
        },
        {
            name: "3->3 unchanged",
            state: {tileLayout: "left", twoPaneLayout: "top-bottom", singlePaneSide: ""},
            oldCount: 3, newCount: 3,
            expected: {tileLayout: "left", twoPaneLayout: "top-bottom", singlePaneSide: ""}
        },
        {
            name: "4->3 unchanged",
            state: {tileLayout: "bottom", twoPaneLayout: "left-stacked", singlePaneSide: ""},
            oldCount: 4, newCount: 3,
            expected: {tileLayout: "bottom", twoPaneLayout: "left-stacked", singlePaneSide: ""}
        },
        {
            name: "3->4 unchanged",
            state: {tileLayout: "top", twoPaneLayout: "right-stacked", singlePaneSide: "right"},
            oldCount: 3, newCount: 4,
            expected: {tileLayout: "top", twoPaneLayout: "right-stacked", singlePaneSide: "right"}
        }
    ]
}

; Runs every transition vector, including the non-mutation check.
; Returns {cases, failures, firstFailure}; firstFailure is "" on a clean run.
QuakeTransitionSelfTest()
{
    vectors := QuakeTransitionVectors()
    failures := 0
    firstFailure := ""

    for vec in vectors
    {
        before := {
            tileLayout: vec.state.tileLayout,
            twoPaneLayout: vec.state.twoPaneLayout,
            singlePaneSide: vec.state.singlePaneSide
        }
        actual := QuakeTransitionState(vec.state, vec.oldCount, vec.newCount)
        mismatch := QTransitionMismatch(vec, actual, before)
        if (mismatch != "")
        {
            failures += 1
            if (firstFailure == "")
                firstFailure := vec.name . ": " . mismatch
        }
    }

    return {cases: vectors.Length, failures: failures, firstFailure: firstFailure}
}

; -------------------------------------------------------------
; Monitor fingerprints (identity and matching, DEC-11)
; -------------------------------------------------------------
; Workspace identity is a fingerprint of the physical display, never an ordinal
; and never its bounds: the trimmed display name is the key, a blank name
; becomes DISPLAY#<index>, and a name shared by two displays gets <name>#<index>
; on every duplicate. Comparing keys case-insensitively is enough because the
; key is stored upper-cased; bounds and DPI are metadata only, so a resolution
; or DPI change keeps the workspace on the same physical display.

; Builds the raw input for one descriptor. Vectors use this so their geometry
; stays readable; the fields are exactly the raw item contract below.
QMonitorRaw(name, index, left, top, right, bottom, primary := false, dpi := 0)
{
    return {name: name, index: index, left: left, top: top,
            right: right, bottom: bottom, primary: primary, dpi: dpi}
}

; Turns raw display items into descriptors with a stable identity key.
; rawItems: Array<{name, index, left, top, right, bottom, primary, dpi}>.
; Returns:  Array<{key, name, index, left, top, right, bottom, primary, dpi,
;                  width, height, cx, cy}>.
; key  is the upper-cased fingerprint used for comparison.
; name keeps the display name, or the DISPLAY#<index> fallback.
; cx/cy are the bounds centre (fractional for odd-sized bounds).
QuakeBuildMonitorDescriptors(rawItems)
{
    names := []
    counts := Map()
    for item in rawItems
    {
        name := Trim(item.name)
        if (name == "")
            name := "DISPLAY#" . item.index
        names.Push(name)
        upper := StrUpper(name)
        counts[upper] := counts.Has(upper) ? counts[upper] + 1 : 1
    }

    descs := []
    for i, item in rawItems
    {
        name := names[i]
        base := (counts[StrUpper(name)] > 1) ? name . "#" . item.index : name
        descs.Push({
            key: StrUpper(base),
            name: name,
            index: item.index,
            left: item.left, top: item.top, right: item.right, bottom: item.bottom,
            primary: item.primary,
            dpi: item.dpi,
            width: item.right - item.left,
            height: item.bottom - item.top,
            cx: (item.left + item.right) / 2,
            cy: (item.top + item.bottom) / 2
        })
    }
    return descs
}

; Overlapping area of two rectangles, in square pixels (0 when they do not
; overlap; touching edges do not count).
QMonitorIntersectionArea(a, b)
{
    left := Max(a.left, b.left)
    top := Max(a.top, b.top)
    right := Min(a.right, b.right)
    bottom := Min(a.bottom, b.bottom)
    if (right <= left || bottom <= top)
        return 0
    return (right - left) * (bottom - top)
}

; Squared Euclidean distance between two descriptor centres, in square pixels.
; Squared is exact integer arithmetic and orders exactly as the distance does.
QMonitorCentreDistance(a, b)
{
    dx := a.cx - b.cx
    dy := a.cy - b.cy
    return dx * dx + dy * dy
}

; True when a candidate beats the current best under the DEC-11 tie-breaks:
; larger overlap, then smaller centre distance, then the new display's primary
; flag, then the lower ordinal. bestCand is 0 when nothing is chosen yet.
QMonitorCandidateBetter(area, dist, cand, bestArea, bestDist, bestCand)
{
    if (!IsObject(bestCand))
        return true
    if (area != bestArea)
        return area > bestArea
    if (dist != bestDist)
        return dist < bestDist
    if ((cand.primary ? 1 : 0) != (bestCand.primary ? 1 : 0))
        return (cand.primary ? 1 : 0)
    return cand.index < bestCand.index
}

; Decides how old displays map onto the current topology.
; oldDescs, newDescs: descriptor arrays from QuakeBuildMonitorDescriptors.
; Returns: Array<{oldKey, newKey, reason, area, distance}> in old-descriptor
;          order. reason is "key" | "overlap" | "nearest"; area is the
;          intersection area and distance the squared centre distance (both 0
;          for a key match). Old descriptors with no match are absent, and a
;          new descriptor is used at most once, so surplus old workspaces stay
;          unmatched instead of being duplicated onto the primary display.
QuakeMatchMonitors(oldDescs, newDescs)
{
    used := []
    for new in newDescs
        used.Push(false)

    slots := []
    for oi, old in oldDescs
    {
        slots.Push(0)
        ; 1. An exact fingerprint keeps the workspace on the same display.
        for ni, new in newDescs
        {
            if (used[ni] || StrUpper(old.key) != StrUpper(new.key))
                continue
            used[ni] := true
            slots[oi] := {
                oldKey: old.key, newKey: new.key, reason: "key",
                area: QMonitorIntersectionArea(old, new), distance: 0
            }
            break
        }
    }

    ; 2. Otherwise the largest overlap, 3. otherwise the nearest centre.
    for oi, old in oldDescs
    {
        if (IsObject(slots[oi]))
            continue
        bestIndex := 0
        bestArea := 0
        bestDist := 0
        for ni, new in newDescs
        {
            if (used[ni])
                continue
            area := QMonitorIntersectionArea(old, new)
            dist := QMonitorCentreDistance(old, new)
            if (QMonitorCandidateBetter(area, dist, new, bestArea, bestDist,
                                        (bestIndex == 0) ? 0 : newDescs[bestIndex]))
            {
                bestIndex := ni
                bestArea := area
                bestDist := dist
            }
        }
        if (bestIndex == 0)
            continue
        used[bestIndex] := true
        slots[oi] := {
            oldKey: old.key,
            newKey: newDescs[bestIndex].key,
            reason: (bestArea > 0) ? "overlap" : "nearest",
            area: bestArea,
            distance: bestDist
        }
    }

    matches := []
    for slot in slots
        if (IsObject(slot))
            matches.Push(slot)
    return matches
}

; Compares one vector's literal match list with the computed one.
; Returns "" on a match, or a short description of the first difference.
QMonitorMatchMismatch(vec, actual)
{
    if (actual.Length != vec.expected.Length)
        return "match count " . actual.Length . " != " . vec.expected.Length

    for i, expected in vec.expected
    {
        got := actual[i]
        if (got.oldKey != expected.oldKey || got.newKey != expected.newKey
            || got.reason != expected.reason || got.area != expected.area
            || got.distance != expected.distance)
            return "match " . i . " (" . got.oldKey . "->" . got.newKey . ","
                . got.reason . "," . got.area . "," . got.distance . ") != ("
                . expected.oldKey . "->" . expected.newKey . ","
                . expected.reason . "," . expected.area . ","
                . expected.distance . ")"
    }
    return ""
}

; Literal match vectors. Every expected tuple is hand-written, never produced by
; calling the builder or the matcher. Displays are 1000x1000 blocks on a common
; origin unless a case states otherwise.
QuakeMonitorMatchVectors()
{
    return [
        {
            name: "same keys keep every display",
            oldItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000, true),
                       QMonitorRaw("right", 2, 1000, 0, 2000, 1000)],
            newItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000, true),
                       QMonitorRaw("right", 2, 1000, 0, 2000, 1000)],
            expected: [
                {oldKey: "LEFT", newKey: "LEFT", reason: "key", area: 1000000, distance: 0},
                {oldKey: "RIGHT", newKey: "RIGHT", reason: "key", area: 1000000, distance: 0}
            ]
        },
        {
            name: "reordered displays match by key",
            oldItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("right", 2, 1000, 0, 2000, 1000, true)],
            newItems: [QMonitorRaw("right", 1, 1000, 0, 2000, 1000, true),
                       QMonitorRaw("left", 2, 0, 0, 1000, 1000)],
            expected: [
                {oldKey: "LEFT", newKey: "LEFT", reason: "key", area: 1000000, distance: 0},
                {oldKey: "RIGHT", newKey: "RIGHT", reason: "key", area: 1000000, distance: 0}
            ]
        },
        {
            name: "middle display removed leaves the survivors exact",
            oldItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("middle", 2, 1000, 0, 2000, 1000),
                       QMonitorRaw("right", 3, 2000, 0, 3000, 1000)],
            newItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("right", 2, 2000, 0, 3000, 1000)],
            expected: [
                {oldKey: "LEFT", newKey: "LEFT", reason: "key", area: 1000000, distance: 0},
                {oldKey: "RIGHT", newKey: "RIGHT", reason: "key", area: 1000000, distance: 0}
            ]
        },
        {
            name: "renamed middle display maps by overlap",
            oldItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("middle", 2, 1000, 0, 2000, 1000),
                       QMonitorRaw("right", 3, 2000, 0, 3000, 1000)],
            newItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("\\.\DISPLAY9", 2, 900, 0, 2100, 1000),
                       QMonitorRaw("right", 3, 2000, 0, 3000, 1000)],
            expected: [
                {oldKey: "LEFT", newKey: "LEFT", reason: "key", area: 1000000, distance: 0},
                {oldKey: "MIDDLE", newKey: "\\.\DISPLAY9", reason: "overlap", area: 1000000, distance: 0},
                {oldKey: "RIGHT", newKey: "RIGHT", reason: "key", area: 1000000, distance: 0}
            ]
        },
        {
            name: "one display added leaves the newcomer unused",
            oldItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("right", 2, 1000, 0, 2000, 1000)],
            newItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("right", 2, 1000, 0, 2000, 1000),
                       QMonitorRaw("extra", 3, 2000, 0, 3000, 1000)],
            expected: [
                {oldKey: "LEFT", newKey: "LEFT", reason: "key", area: 1000000, distance: 0},
                {oldKey: "RIGHT", newKey: "RIGHT", reason: "key", area: 1000000, distance: 0}
            ]
        },
        {
            name: "resolution change keeps the key",
            oldItems: [QMonitorRaw("main", 1, 0, 0, 1920, 1040)],
            newItems: [QMonitorRaw("main", 1, 0, 0, 2560, 1440)],
            expected: [
                {oldKey: "MAIN", newKey: "MAIN", reason: "key", area: 1996800, distance: 0}
            ]
        },
        {
            name: "primary change keeps both keys",
            oldItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000, true),
                       QMonitorRaw("right", 2, 1000, 0, 2000, 1000)],
            newItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("right", 2, 1000, 0, 2000, 1000, true)],
            expected: [
                {oldKey: "LEFT", newKey: "LEFT", reason: "key", area: 1000000, distance: 0},
                {oldKey: "RIGHT", newKey: "RIGHT", reason: "key", area: 1000000, distance: 0}
            ]
        },
        {
            name: "duplicate names get their own ordinal",
            oldItems: [QMonitorRaw("Monitor", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("MONITOR", 2, 1000, 0, 2000, 1000)],
            newItems: [QMonitorRaw("monitor", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("Monitor", 2, 1000, 0, 2000, 1000)],
            expected: [
                {oldKey: "MONITOR#1", newKey: "MONITOR#1", reason: "key", area: 1000000, distance: 0},
                {oldKey: "MONITOR#2", newKey: "MONITOR#2", reason: "key", area: 1000000, distance: 0}
            ]
        },
        {
            name: "blank name becomes DISPLAY#index",
            oldItems: [QMonitorRaw("", 3, 0, 0, 1000, 1000)],
            newItems: [QMonitorRaw("   ", 3, 0, 0, 1000, 1000)],
            expected: [
                {oldKey: "DISPLAY#3", newKey: "DISPLAY#3", reason: "key", area: 1000000, distance: 0}
            ]
        },
        {
            name: "largest overlap wins even when its centre is farther",
            oldItems: [QMonitorRaw("a", 1, 0, 0, 1000, 1000)],
            newItems: [QMonitorRaw("p", 1, 900, 0, 1100, 1000),
                       QMonitorRaw("q", 2, -2000, -2000, 1100, 1100)],
            expected: [
                {oldKey: "A", newKey: "Q", reason: "overlap", area: 1000000, distance: 1805000}
            ]
        },
        {
            name: "no overlap takes the nearest centre",
            oldItems: [QMonitorRaw("a", 1, 0, 0, 1000, 1000)],
            newItems: [QMonitorRaw("p", 1, 3000, 0, 4000, 1000),
                       QMonitorRaw("q", 2, 2000, 0, 3000, 1000)],
            expected: [
                {oldKey: "A", newKey: "Q", reason: "nearest", area: 0, distance: 4000000}
            ]
        },
        {
            name: "an empty new set matches nothing",
            oldItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("right", 2, 1000, 0, 2000, 1000)],
            newItems: [],
            expected: []
        },
        {
            name: "one new display is never duplicated onto two old ones",
            oldItems: [QMonitorRaw("left", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("right", 2, 1000, 0, 2000, 1000)],
            newItems: [QMonitorRaw("only", 1, 0, 0, 1000, 1000, true)],
            expected: [
                {oldKey: "LEFT", newKey: "ONLY", reason: "overlap", area: 1000000, distance: 0}
            ]
        },
        {
            name: "an equal-distance nearest tie takes the primary flag",
            oldItems: [QMonitorRaw("a", 1, 0, 0, 1000, 1000)],
            newItems: [QMonitorRaw("p", 1, 5000, 0, 6000, 1000),
                       QMonitorRaw("q", 2, -5000, 0, -4000, 1000, true)],
            expected: [
                {oldKey: "A", newKey: "Q", reason: "nearest", area: 0, distance: 25000000}
            ]
        },
        {
            name: "equal overlap areas take the smaller centre distance",
            oldItems: [QMonitorRaw("a", 1, 0, 0, 1000, 1000)],
            newItems: [QMonitorRaw("p", 1, 900, 0, 1400, 400),
                       QMonitorRaw("q", 2, 900, 0, 1300, 400)],
            expected: [
                {oldKey: "A", newKey: "Q", reason: "overlap", area: 40000, distance: 450000}
            ]
        },
        {
            name: "an exact key beats a larger overlap",
            oldItems: [QMonitorRaw("a", 1, 0, 0, 1000, 1000)],
            newItems: [QMonitorRaw("b", 1, 0, 0, 1000, 1000),
                       QMonitorRaw("a", 2, 2000, 0, 3000, 1000)],
            expected: [
                {oldKey: "A", newKey: "A", reason: "key", area: 0, distance: 0}
            ]
        },
        {
            name: "an equal-distance tie without a primary takes the lower index",
            oldItems: [QMonitorRaw("a", 1, 0, 0, 1000, 1000)],
            newItems: [QMonitorRaw("p", 5, 5000, 0, 6000, 1000),
                       QMonitorRaw("q", 2, -5000, 0, -4000, 1000)],
            expected: [
                {oldKey: "A", newKey: "Q", reason: "nearest", area: 0, distance: 25000000}
            ]
        }
    ]
}

; Runs every monitor-match vector through the builder and the matcher.
; Returns {cases, failures, firstFailure}; firstFailure is "" on a clean run.
QuakeMonitorMatchSelfTest()
{
    vectors := QuakeMonitorMatchVectors()
    failures := 0
    firstFailure := ""

    for vec in vectors
    {
        oldDescs := QuakeBuildMonitorDescriptors(vec.oldItems)
        newDescs := QuakeBuildMonitorDescriptors(vec.newItems)
        actual := QuakeMatchMonitors(oldDescs, newDescs)
        mismatch := QMonitorMatchMismatch(vec, actual)
        if (mismatch != "")
        {
            failures += 1
            if (firstFailure == "")
                firstFailure := vec.name . ": " . mismatch
        }
    }

    return {cases: vectors.Length, failures: failures, firstFailure: firstFailure}
}

; -------------------------------------------------------------
; Directional target (one chooser for focus and swap)
; -------------------------------------------------------------
; Picks the nearest pane centre in a direction from the active pane's centre.
; This is the single source of the scan, threshold, distance and tie-break
; rule that FocusDirection and SwapDirection used to duplicate. It is pure: it
; reads only the caller's items and returns an HWND (or 0).
;
; items: Array<{hwnd, cx, cy}>; cx/cy are window centres in physical pixels.
;        The item whose hwnd equals excludeHwnd supplies the active centre.
; dir:   "left" | "right" | "up" | "down".
; Returns the chosen hwnd, or 0 when there is no valid candidate (including
; when excludeHwnd is not present in items, so no active centre is known).
QuakeChooseDirectionalTarget(items, dir, excludeHwnd, thresholdPx, tiePx)
{
    acx := 0
    acy := 0
    haveActive := false
    for item in items
    {
        if (item.hwnd == excludeHwnd)
        {
            acx := item.cx
            acy := item.cy
            haveActive := true
            break
        }
    }
    if (!haveActive)
        return 0

    bestHwnd := 0
    bestDist := 99999999
    bestTcx  := 0
    bestTcy  := 0
    seen := Map()

    for item in items
    {
        if (item.hwnd == excludeHwnd)
            continue
        if (seen.Has(item.hwnd))
            continue
        seen[item.hwnd] := true

        tcx := item.cx
        tcy := item.cy

        valid := false
        if (dir == "left"  && tcx < acx - thresholdPx)
            valid := true
        else if (dir == "right" && tcx > acx + thresholdPx)
            valid := true
        else if (dir == "up"    && tcy < acy - thresholdPx)
            valid := true
        else if (dir == "down"  && tcy > acy + thresholdPx)
            valid := true

        if (!valid)
            continue

        dist := (tcx - acx)**2 + (tcy - acy)**2
        ; Tie-breaking for equidistant targets:
        ; For horizontal navigation (left/right), prefer higher up (smaller tcy).
        ; For vertical navigation (up/down), prefer further left (smaller tcx).
        isBetter := false
        if (dist < bestDist - tiePx)
            isBetter := true
        else if (Abs(dist - bestDist) <= tiePx)
        {
            if (dir == "left" || dir == "right")
                isBetter := (tcy < bestTcy)
            else
                isBetter := (tcx < bestTcx)
        }

        if (isBetter)
        {
            bestDist := dist
            bestHwnd := item.hwnd
            bestTcx  := tcx
            bestTcy  := tcy
        }
    }

    return bestHwnd
}

; Literal direction vectors. The active pane (hwnd 100) sits at (1000, 1000)
; in every case; threshold and tie are the production values. Expectations are
; written out by hand and are never produced by calling the chooser.
QuakeDirectionVectors()
{
    return [
        ; ---- threshold: exactly at it is invalid, one pixel past is valid ----
        {
            name: "left at threshold is invalid",
            items: [{hwnd: 100, cx: 1000, cy: 1000}, {hwnd: 1, cx: 950, cy: 1000}],
            dir: "left", exclude: 100, threshold: 50, tie: 100,
            expected: 0
        },
        {
            name: "left one past threshold is valid",
            items: [{hwnd: 100, cx: 1000, cy: 1000}, {hwnd: 1, cx: 949, cy: 1000}],
            dir: "left", exclude: 100, threshold: 50, tie: 100,
            expected: 1
        },
        {
            name: "right at threshold is invalid",
            items: [{hwnd: 100, cx: 1000, cy: 1000}, {hwnd: 1, cx: 1050, cy: 1000}],
            dir: "right", exclude: 100, threshold: 50, tie: 100,
            expected: 0
        },
        {
            name: "right one past threshold is valid",
            items: [{hwnd: 100, cx: 1000, cy: 1000}, {hwnd: 1, cx: 1051, cy: 1000}],
            dir: "right", exclude: 100, threshold: 50, tie: 100,
            expected: 1
        },
        {
            name: "up at threshold is invalid",
            items: [{hwnd: 100, cx: 1000, cy: 1000}, {hwnd: 1, cx: 1000, cy: 950}],
            dir: "up", exclude: 100, threshold: 50, tie: 100,
            expected: 0
        },
        {
            name: "up one past threshold is valid",
            items: [{hwnd: 100, cx: 1000, cy: 1000}, {hwnd: 1, cx: 1000, cy: 949}],
            dir: "up", exclude: 100, threshold: 50, tie: 100,
            expected: 1
        },
        {
            name: "down at threshold is invalid",
            items: [{hwnd: 100, cx: 1000, cy: 1000}, {hwnd: 1, cx: 1000, cy: 1050}],
            dir: "down", exclude: 100, threshold: 50, tie: 100,
            expected: 0
        },
        {
            name: "down one past threshold is valid",
            items: [{hwnd: 100, cx: 1000, cy: 1000}, {hwnd: 1, cx: 1000, cy: 1051}],
            dir: "down", exclude: 100, threshold: 50, tie: 100,
            expected: 1
        },

        ; ---- nearest wins when distances are clearly apart ------------------
        {
            name: "left nearest wins",
            items: [{hwnd: 100, cx: 1000, cy: 1000},
                    {hwnd: 1, cx: 800, cy: 1000},
                    {hwnd: 2, cx: 500, cy: 1000}],
            dir: "left", exclude: 100, threshold: 50, tie: 100,
            expected: 1
        },
        {
            name: "up nearest wins",
            items: [{hwnd: 100, cx: 1000, cy: 1000},
                    {hwnd: 1, cx: 1000, cy: 800},
                    {hwnd: 2, cx: 1000, cy: 500}],
            dir: "up", exclude: 100, threshold: 50, tie: 100,
            expected: 1
        },

        ; ---- equal distance: horizontal prefers smaller tcy, vertical tcx ---
        {
            name: "left equal distance prefers smaller tcy",
            items: [{hwnd: 100, cx: 1000, cy: 1000},
                    {hwnd: 1, cx: 900, cy: 900},
                    {hwnd: 2, cx: 900, cy: 1100}],
            dir: "left", exclude: 100, threshold: 50, tie: 100,
            expected: 1
        },
        {
            name: "up equal distance prefers smaller tcx",
            items: [{hwnd: 100, cx: 1000, cy: 1000},
                    {hwnd: 1, cx: 900, cy: 900},
                    {hwnd: 2, cx: 1100, cy: 900}],
            dir: "up", exclude: 100, threshold: 50, tie: 100,
            expected: 1
        },

        ; ---- inside the tie window the tie-break can beat a nearer pane -----
        {
            name: "left tie window lets smaller tcy win",
            items: [{hwnd: 100, cx: 1000, cy: 1000},
                    {hwnd: 1, cx: 949, cy: 1000},
                    {hwnd: 2, cx: 949, cy: 999}],
            dir: "left", exclude: 100, threshold: 50, tie: 100,
            expected: 2
        },
        {
            name: "up tie window lets smaller tcx win",
            items: [{hwnd: 100, cx: 1000, cy: 1000},
                    {hwnd: 1, cx: 1000, cy: 949},
                    {hwnd: 2, cx: 999, cy: 949}],
            dir: "up", exclude: 100, threshold: 50, tie: 100,
            expected: 2
        },

        ; ---- exclusion, duplicates and empty results ------------------------
        {
            name: "active pane is never its own target",
            items: [{hwnd: 100, cx: 1000, cy: 1000}],
            dir: "left", exclude: 100, threshold: 50, tie: 100,
            expected: 0
        },
        {
            name: "duplicate candidate hwnd is counted once",
            items: [{hwnd: 100, cx: 1000, cy: 1000},
                    {hwnd: 7, cx: 900, cy: 1000},
                    {hwnd: 7, cx: 900, cy: 1000}],
            dir: "left", exclude: 100, threshold: 50, tie: 100,
            expected: 7
        },
        {
            name: "no candidate in the requested direction",
            items: [{hwnd: 100, cx: 1000, cy: 1000}, {hwnd: 5, cx: 1100, cy: 1000}],
            dir: "left", exclude: 100, threshold: 50, tie: 100,
            expected: 0
        },
        {
            name: "missing active item has no centre",
            items: [{hwnd: 7, cx: 900, cy: 1000}],
            dir: "left", exclude: 100, threshold: 50, tie: 100,
            expected: 0
        }
    ]
}

; Runs every direction vector through the chooser.
; Returns {cases, failures, firstFailure}; firstFailure is "" on a clean run.
QuakeDirectionSelfTest()
{
    vectors := QuakeDirectionVectors()
    failures := 0
    firstFailure := ""

    for vec in vectors
    {
        actual := QuakeChooseDirectionalTarget(vec.items, vec.dir, vec.exclude, vec.threshold, vec.tie)
        if (actual != vec.expected)
        {
            failures += 1
            if (firstFailure == "")
                firstFailure := vec.name . ": got " . actual . ", expected " . vec.expected
        }
    }

    return {cases: vectors.Length, failures: failures, firstFailure: firstFailure}
}
