package com.example.stark_group_vms.specification;

import com.example.stark_group_vms.dto.MaintenanceFilter;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import jakarta.persistence.criteria.Expression;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** Fleet-wide maintenance filtering. See {@link VehicleSpecifications}. */
public final class MaintenanceSpecifications {

    private MaintenanceSpecifications() {
    }

    public static Specification<MaintenanceRecord> matching(MaintenanceFilter filter) {
        return (root, query, builder) -> {
            List<Predicate> predicates = new ArrayList<>();

            String search = normalize(filter.search());
            if (search != null) {
                String pattern = "%" + search + "%";
                Expression<String> vehicleNumber = root.get("vehicle").get("vehicleNumber");
                predicates.add(builder.or(
                        builder.like(builder.lower(vehicleNumber), pattern),
                        builder.like(builder.lower(root.get("workshopName")), pattern),
                        builder.like(builder.lower(root.get("workshopContact")), pattern),
                        builder.like(builder.lower(root.get("notes")), pattern)));
            }

            if (filter.maintenanceType() != null) {
                predicates.add(builder.equal(root.get("maintenanceType"),
                        filter.maintenanceType()));
            }
            if (filter.vehicleId() != null) {
                predicates.add(builder.equal(root.get("vehicle").get("id"), filter.vehicleId()));
            }

            // A half-open range is allowed: "everything since March" needs only `from`.
            Expression<LocalDate> serviceDate = root.get("serviceDate");
            if (filter.from() != null) {
                predicates.add(builder.greaterThanOrEqualTo(serviceDate, filter.from()));
            }
            if (filter.to() != null) {
                predicates.add(builder.lessThanOrEqualTo(serviceDate, filter.to()));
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
