package com.example.stark_group_vms.enums;

/**
 * How urgent an alert is. Two levels, not five: the only distinction that changes
 * what anyone does is whether the date has already passed.
 */
public enum AlertSeverity {

    /** The date has passed: the paper is invalid, the licence lapsed, the service overdue. */
    CRITICAL,

    /** The date is near but not reached. Still time to act. */
    WARNING
}
