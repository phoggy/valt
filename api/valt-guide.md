---
layout: default
title: "valt/guide"
parent: "Internals"
grand_parent: API Reference
nav_order: 16
---

# valt/guide

valt's guide to keys, passphrases and the paper key (etc/guide.html): installed with valt, so that it can be read offline and matches the version installed. Opening it, the essentials for when it cannot be opened, and the web site's copy, which is made from it.

## Functions

| | |
|---|---|
| [**valtGuideFile**](#valtguidefile) | Output the path of the guide installed with valt. |
| [**valtGuideCopy**](#valtguidecopy) | Output the path of the user's copy of the guide installed with valt (guide.html in the valt config directory), updating it first if it differs. |
| [**openValtGuide**](#openvaltguide) | Open the guide installed with valt (its copy. |
| [**valtGuideSeen**](#valtguideseen) | Succeeds if the guide has been opened in a browser here, by openValtGuide (as 'valt guide' and setup do). |
| [**openLocalPage**](#openlocalpage) | Open a local web page (an HTML file) in the default web browser, rather than whatever application opens HTML files. |
| [**showGuideEssentials**](#showguideessentials) | Show the essentials of the guide, and where to read all of it: for when it cannot be opened, e.g. in an SSH session. |
| [**writeSiteGuide**](#writesiteguide) | Write the guide for valt's web site (a Jekyll page). |
{: .list-table}

### valtGuideFile()

Output the path of the guide installed with valt.

### valtGuideCopy()

Output the path of the user's copy of the guide installed with valt (guide.html in the valt config directory),
updating it first if it differs. Browsers are given the copy: macOS cannot open files for them on a volume hidden
from Finder, as the Nix store is.

### openValtGuide()

Open the guide installed with valt (its copy: see valtGuideCopy) in the default web browser, and note that it has
been seen (see valtGuideSeen). Fails if it cannot be opened here, e.g. in an SSH session (see showGuideEssentials).

### valtGuideSeen()

Succeeds if the guide has been opened in a browser here, by openValtGuide (as 'valt guide' and setup do).
Showing its essentials, or where to read it, does not count.

### openLocalPage()

Open a local web page (an HTML file) in the default web browser, rather than whatever application opens HTML files:
on macOS, the app registered for https links, since the page's own file type may be handled by another app (e.g. an
editor). Fails if there is no display to show it on, e.g. in an SSH session (see canOpenUrls). The page must not be
on a volume macOS hides from Finder: browsers cannot be given files there.


*args*

| | |
|---|---|
| `pageFile` *(file)* | The page. |
{: .args-table}

### showGuideEssentials()

Show the essentials of the guide, and where to read all of it: for when it cannot be opened, e.g. in an SSH session.

### writeSiteGuide()

Write the guide for valt's web site (a Jekyll page): the part of the guide installed with valt between its guide
markers, wrapped in etc/guide-site-head.html (its front matter and styles) and etc/guide-site-tail.html (its
script).


*args*

| | |
|---|---|
| `outputFile` *(string)* | Path to write the guide to, e.g. guide/index.html in the pages dir. |
{: .args-table}
