package com.example.stark_group_vms.specification;

import com.example.stark_group_vms.dto.AssignmentFilter;
import com.example.stark_group_vms.entity.DriverAssignment;
import jakarta.persistence.criteria.Expression;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.util.ArrayList;
import java.util.List;

/** Assignment history filtering. See {@link VehicleSpecifications}. */
public final class AssignmentSpecifications {

    private AssignmentSpecifications() {
    }

    public static Specification<DriverAssignment> matching(AssignmentFilter filter) {
        return (root, query, builder) -> {
            List<Predicate> predicates = new ArrayList<>();

            String search = normalize(filter.search());
            if (search != null) {
                String pattern = "%" + search + "%";
                Expression<String> vehicleNumber = root.get("vehicle").get("vehicleNumber");
                predicates.add(builder.or(
                        builder.like(builder.lower(vehicleNumber), pattern),
                        // The recorded name, not the driver's current one, so a search
                        // finds the spell as the history describes it.
                        builder.like(builder.lower(root.get("driverName")), pattern)));
            }

            if (filter.vehicleId() != null) {
                predicates.add(builder.equal(root.get("vehicle").get("id"), filter.vehicleId()));
            }
            if (filter.driverId() != null) {
                predicates.add(builder.equal(root.get("driver").get("id"), filter.driverId()));
            }
            if (filter.active() != null) {
                Expression<?> releasedAt = root.get("releasedAt");
                predicates.add(filter.active()
                        ? builder.isNull(releasedAt)
                        : builder.isNotNull(releasedAt));
            }

            // Dates are inclusive and compared against the start of the spell: a
            // spell belongs to the day it began. The bounds are independent, so a
            // half-open range is a valid question.
            if (filter.from() != null) {
                predicates.add(builder.greaterThanOrEqualTo(root.get("assignedAt"),
                        filter.from().atStartOfDay()));
            }
            if (filter.to() != null) {
                predicates.add(builder.lessThan(root.get("assignedAt"),
                        filter.to().plusDays(1).atStartOfDay()));
            }

            return builder.and(predicates.toArray(new Predicate[0]));
        };
    }

    private static String normalize(String search) {
        if (search == null || search.isBlank()) {
            return null;
        }
        return search.trim().toLowerCase();
    }
}
