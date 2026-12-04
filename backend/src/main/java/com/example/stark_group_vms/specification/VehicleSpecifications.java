package com.example.stark_group_vms.specification;

import com.example.stark_group_vms.dto.VehicleFilter;
import com.example.stark_group_vms.entity.Vehicle;
import jakarta.persistence.criteria.CriteriaBuilder;
import jakarta.persistence.criteria.Expression;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.util.ArrayList;
import java.util.List;

/**
 * Filtering is built with the Criteria API rather than derived query methods: the
 * filters are independently optional, and the number of derived methods needed to
 * cover every combination grows with every new one. No native or JPQL string is
 * written, so the queries stay portable.
 */
public final class VehicleSpecifications {

    /** Every field {@code search} looks through. Vehicle number comes first by design. */
    private static final List<String> SEARCHABLE_FIELDS =
            List.of("vehicleNumber", "brand", "model", "color", "driverName", "driverPhone");

    private VehicleSpecifications() {
    }

    public static Specification<Vehicle> matching(VehicleFilter filter) {
        return (root, query, builder) -> {
            List<Predicate> predicates = new ArrayList<>();

            String search = normalize(filter.search());
            if (search != null) {
                String pattern = "%" + search + "%";
                List<Predicate> anyField = new ArrayList<>();
                for (String field : SEARCHABLE_FIELDS) {
                    Expression<String> column = root.get(field);
                    anyField.add(builder.like(builder.lower(column), pattern));
                }
                predicates.add(builder.or(anyField.toArray(new Predicate[0])));
            }

            addEquals(predicates, builder, root.get("status"), filter.status());
            addEquals(predicates, builder, root.get("vehicleType"), filter.vehicleType());
            addEquals(predicates, builder, root.get("fuelType"), filter.fuelType());
            // Built inside the branch on purpose: dereferencing driver.id would add an
            // implicit inner join to the query even when the filter is absent, which
            // would quietly drop every vehicle without a driver from an unfiltered list.
            if (filter.driverId() != null) {
                predicates.add(builder.equal(root.get("driver").get("id"), filter.driverId()));
            }

            // Whether a driver is assigned at all, which is the question the
            // dashboard's withDriver and withoutDriver counts answer. Comparing the
            // association itself reads the foreign key and needs no join.
            if (filter.assigned() != null) {
                Expression<?> driver = root.get("driver");
                predicates.add(filter.assigned()
                        ? builder.isNotNull(driver)
                        : builder.isNull(driver));
            }

            // An empty conjunction matches everything, which is what an empty filter means.
            return builder.and(predicates.toArray(new Predicate[0]));
        };
    }

    private static void addEquals(List<Predicate> predicates, CriteriaBuilder builder,
                                  Expression<?> column, Object value) {
        if (value != null) {
            predicates.add(builder.equal(column, value));
        }
    }

    /** Lower-cased for a case-insensitive LIKE; blank is treated as absent. */
    private static String normalize(String search) {
        if (search == null || search.isBlank()) {
            return null;
        }
        return search.trim().toLowerCase();
    }
}
