#!/bin/bash
# The units of box alerts, brought up to date when it is on

#shellcheck source=sources/functions/utils
. /etc/swizzin/sources/functions/utils
#shellcheck source=sources/functions/alerts
. /etc/swizzin/sources/functions/alerts

[[ ! -f $alerts_info ]] || alerts_units
